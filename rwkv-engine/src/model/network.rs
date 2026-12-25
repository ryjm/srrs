// Copyright: Ankitects Pty Ltd and contributors
// License: GNU AGPL, version 3 or later; http://www.gnu.org/licenses/agpl.html
// Extracted from rslib/src/rwkv/engine.rs and rslib/src/rwkv/architecture.rs
// (Anki fork, 17c63ab7f985), small-model engine (feature rwkv-sm40).

use std::io;

use super::exp::exp_in_place;
use super::features::CARD_FEATURES;
use super::weights::WeightMap;

const D_MODEL: usize = 64;
const HEAD_DIM: usize = 128;
const HEADS: usize = 4;
const HEAD_SIZE: usize = D_MODEL / HEADS;
const TIME_MIX_INPUTS: usize = 8;
const MODULE_LAYERS: [usize; 5] = [2, 4, 1, 3, 3];
const CHANNEL_MIXER_DIMS: [usize; 5] = [64; 5];
const LAYER_STEPS: &[(usize, usize)] = &[
    (0, 0),
    (1, 0),
    (2, 0),
    (3, 0),
    (4, 0),
    (0, 1),
    (1, 1),
    (3, 1),
    (4, 1),
    (1, 2),
    (3, 2),
    (4, 2),
    (1, 3),
];
const MAX_CHANNEL_MIXER_DIM: usize = 256;
const MAX_LORA_RANK: usize = 16;
/// Inputs `note_id_is_nan`, `deck_id_is_nan` and `preset_id_is_nan`.
const MISSING_ID_FLAG_FEATURES: std::ops::Range<usize> = 13..16;

fn channel_mixer_present(module: usize, layer: usize) -> bool {
    matches!((module, layer), (0, 0) | (1, 0) | (1, 3) | (2, 0))
}

pub(super) struct SrsModel {
    features_0: Linear,
    features_norm: Norm,
    features_3: Linear,
    modules: Vec<RwkvModule>,
    prehead_norm: Norm,
    head_p_0: Linear,
    p_linear: Linear,
    /// Leak-free checkpoints were trained with the three missing-ID flags
    /// (inputs 13..15) always zero.
    pub(super) leak_free_inputs: bool,
}

pub(super) struct ReviewRetrievabilityScratch {
    feature_hidden: [f32; HEAD_DIM],
    normalized_features: [f32; HEAD_DIM],
    module: ModuleQueryScratch,
    prehead: [f32; D_MODEL],
    head: [f32; HEAD_DIM],
    logits: [f32; 4],
    probabilities: [f32; 4],
}

impl Default for ReviewRetrievabilityScratch {
    fn default() -> Self {
        Self {
            feature_hidden: [0.0; HEAD_DIM],
            normalized_features: [0.0; HEAD_DIM],
            module: ModuleQueryScratch::default(),
            prehead: [0.0; D_MODEL],
            head: [0.0; HEAD_DIM],
            logits: [0.0; 4],
            probabilities: [0.0; 4],
        }
    }
}

impl SrsModel {
    /// Refuses the tiny model (no `rwkv_modules.0.blocks.1.` tensor), whose
    /// one card layer does not match SM98.
    pub(super) fn from_weights(weights: WeightMap) -> io::Result<Self> {
        let card_second_layer = "rwkv_modules.0.blocks.1.";
        if !weights
            .tensors
            .keys()
            .any(|name| name.starts_with(card_second_layer))
        {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "RWKV weights do not match the model",
            ));
        }
        let modules = MODULE_LAYERS
            .iter()
            .enumerate()
            .map(|(module_id, layer_count)| RwkvModule::load(&weights, module_id, *layer_count))
            .collect::<io::Result<Vec<_>>>()?;

        Ok(Self {
            features_0: weights.linear("features2card.0", CARD_FEATURES, HEAD_DIM, true)?,
            features_norm: weights.layer_norm("features2card.2", HEAD_DIM, 1e-5)?,
            features_3: weights.linear("features2card.3", HEAD_DIM, D_MODEL, true)?,
            modules,
            prehead_norm: weights.layer_norm("prehead_norm", D_MODEL, 1e-5)?,
            head_p_0: weights.linear("head_p.0", D_MODEL, HEAD_DIM, true)?,
            p_linear: weights.linear("p_linear", HEAD_DIM, 4, true)?,
            leak_free_inputs: false,
        })
    }

    /// Zeroes the inputs this checkpoint never saw set: feature 22 for the
    /// small architecture and, for leak-free checkpoints, the missing note,
    /// deck and preset flags.
    fn zero_unused_features(&self, features: &mut [f32]) {
        features[22] = 0.0;
        if self.leak_free_inputs {
            features[MISSING_ID_FLAG_FEATURES].fill(0.0);
        }
    }

    fn feature_mlp(&self, features: &mut [f32]) -> Vec<f32> {
        self.zero_unused_features(features);
        let mut x = self.features_0.apply(features);
        silu_in_place(&mut x);
        x = self.features_norm.apply(&x);
        x = self.features_3.apply(&x);
        silu_in_place(&mut x);
        x
    }

    /// The recurrent trunk of the per-review answer pass; the heads do not
    /// feed the next state and are not computed.
    pub(super) fn review_next_state(
        &self,
        features: &mut [f32],
        state: SrsStateRef<'_>,
    ) -> SrsState {
        let x = self.feature_mlp(features);

        let states = [
            state.card,
            state.deck,
            state.note,
            state.preset,
            state.global,
        ];
        let mut x = x;
        // Layer zero saves each module's unnormalized value for its later layers.
        let mut v0 = [[0.0; D_MODEL]; 5];
        let mut scratch = TimeMixerScratch::default();
        let mut next: [Vec<LayerState>; 5] = std::array::from_fn(|_| Vec::new());
        for &(module_id, layer_id) in LAYER_STEPS {
            let previous = states[module_id].and_then(|state| state.layers.get(layer_id));
            let (out, layer_state) = self.modules[module_id].layers[layer_id].run(
                &x,
                &mut v0[module_id],
                previous,
                &mut scratch,
            );
            x = out;
            next[module_id].push(layer_state);
        }
        let [card, deck, note, preset, global] = std::array::from_fn(|id| ModuleState {
            layers: std::mem::take(&mut next[id]),
        });

        SrsState {
            card,
            deck,
            note,
            preset,
            global,
        }
    }

    pub(super) fn review_retrievability_features(
        &self,
        features: &mut [f32],
        state: SrsStateRef<'_>,
        scratch: &mut ReviewRetrievabilityScratch,
    ) -> f32 {
        self.zero_unused_features(features);
        self.features_0
            .apply_into(features, &mut scratch.feature_hidden);
        silu_in_place(&mut scratch.feature_hidden);
        self.features_norm
            .apply_into(&scratch.feature_hidden, &mut scratch.normalized_features);
        let mut x = [0.0; D_MODEL];
        self.features_3
            .apply_into(&scratch.normalized_features, &mut x);
        silu_in_place(&mut x);

        let states = [
            state.card,
            state.deck,
            state.note,
            state.preset,
            state.global,
        ];
        let mut v0 = [[0.0; D_MODEL]; 5];
        for &(module_id, layer_id) in LAYER_STEPS {
            let previous = states[module_id].and_then(|state| state.layers.get(layer_id));
            self.modules[module_id].layers[layer_id].run_query_into(
                &x,
                &mut v0[module_id],
                previous,
                &mut scratch.module.next,
                &mut scratch.module.layer,
            );
            x = scratch.module.next;
        }

        self.prehead_norm.apply_into(&x, &mut scratch.prehead);
        self.head_p_0
            .apply_into(&scratch.prehead, &mut scratch.head);
        relu_in_place(&mut scratch.head);
        self.p_linear.apply_into(&scratch.head, &mut scratch.logits);
        softmax_into(&scratch.logits, &mut scratch.probabilities);
        1.0 - scratch.probabilities[0]
    }
}

#[derive(Clone, Copy)]
pub(super) struct SrsStateRef<'a> {
    pub(super) card: Option<&'a ModuleState>,
    pub(super) deck: Option<&'a ModuleState>,
    pub(super) note: Option<&'a ModuleState>,
    pub(super) preset: Option<&'a ModuleState>,
    pub(super) global: Option<&'a ModuleState>,
}

pub(super) struct SrsState {
    pub(super) card: ModuleState,
    pub(super) deck: ModuleState,
    pub(super) note: ModuleState,
    pub(super) preset: ModuleState,
    pub(super) global: ModuleState,
}

struct RwkvModule {
    layers: Vec<RwkvLayer>,
}

struct ModuleQueryScratch {
    next: [f32; D_MODEL],
    layer: LayerQueryScratch,
}

impl Default for ModuleQueryScratch {
    fn default() -> Self {
        Self {
            next: [0.0; D_MODEL],
            layer: LayerQueryScratch::default(),
        }
    }
}

impl RwkvModule {
    fn load(weights: &WeightMap, module_id: usize, layer_count: usize) -> io::Result<Self> {
        let mut layers = Vec::with_capacity(layer_count);
        for layer_id in 0..layer_count {
            layers.push(RwkvLayer::load(weights, module_id, layer_id)?);
        }
        Ok(Self { layers })
    }
}

#[derive(Clone)]
pub(super) struct ModuleState {
    layers: Vec<LayerState>,
}

struct RwkvLayer {
    time_mixer: TimeMixer,
    channel_mixer: Option<ChannelMixer>,
}

struct LayerQueryScratch {
    time_output: [f32; D_MODEL],
    time: TimeMixerScratch,
    channel: ChannelMixerQueryScratch,
}

impl Default for LayerQueryScratch {
    fn default() -> Self {
        Self {
            time_output: [0.0; D_MODEL],
            time: TimeMixerScratch::default(),
            channel: ChannelMixerQueryScratch::default(),
        }
    }
}

impl RwkvLayer {
    fn load(weights: &WeightMap, module_id: usize, layer_id: usize) -> io::Result<Self> {
        Ok(Self {
            time_mixer: TimeMixer::load(weights, module_id, layer_id)?,
            channel_mixer: if channel_mixer_present(module_id, layer_id) {
                Some(ChannelMixer::load(weights, module_id, layer_id)?)
            } else {
                None
            },
        })
    }

    fn run(
        &self,
        input: &[f32],
        v0: &mut [f32; D_MODEL],
        state: Option<&LayerState>,
        scratch: &mut TimeMixerScratch,
    ) -> (Vec<f32>, LayerState) {
        let (x, time_state) = self.time_mixer.run(
            input,
            v0,
            state.and_then(|state| state.time.as_ref()),
            scratch,
        );
        let (x, channel_shift) = match &self.channel_mixer {
            Some(mixer) => {
                let (x, shift) =
                    mixer.run(&x, state.and_then(|state| state.channel_shift.as_ref()));
                (x, Some(shift))
            }
            None => (x, None),
        };
        (
            x,
            LayerState {
                time: Some(time_state),
                channel_shift,
            },
        )
    }

    fn run_query_into(
        &self,
        input: &[f32],
        v0: &mut [f32; D_MODEL],
        state: Option<&LayerState>,
        out: &mut [f32; D_MODEL],
        scratch: &mut LayerQueryScratch,
    ) {
        self.time_mixer.run_into(
            input,
            v0,
            state.and_then(|state| state.time.as_ref()),
            &mut scratch.time_output,
            &mut scratch.time,
            None,
        );
        let Some(mixer) = &self.channel_mixer else {
            *out = scratch.time_output;
            return;
        };
        mixer.run_query_into(
            &scratch.time_output,
            state.and_then(|state| state.channel_shift.as_deref()),
            out,
            &mut scratch.channel,
        );
    }
}

#[derive(Clone)]
struct LayerState {
    time: Option<TimeState>,
    channel_shift: Option<Vec<f32>>,
}

struct TimeMixer {
    layer_id: usize,
    layer_norm: Norm,
    rkvdag_lerp: Vec<f32>,
    bonus: Vec<f32>,
    w_r: Linear,
    w_k: Linear,
    w_v: Linear,
    w_o: Linear,
    k_scale_linear: Linear,
    v_scale_linear: Linear,
    v_lora: LoraSimple,
    a_lora: LoraSimple,
    d_lora: LoraSimple,
    lora_a_g: Linear,
    lora_b_g: Linear,
    out_group_norm: Norm,
}

struct TimeMixerScratch {
    x: [f32; D_MODEL],
    mixed: [[f32; D_MODEL]; TIME_MIX_INPUTS],
    r: [f32; D_MODEL],
    k: [f32; D_MODEL],
    v: [f32; D_MODEL],
    k_scale: [f32; HEADS],
    v_scale: [f32; HEADS],
    a: [f32; D_MODEL],
    g: [f32; D_MODEL],
    w: [f32; D_MODEL],
    k_deformed: [f32; D_MODEL],
    timestep_out: [f32; D_MODEL],
    temp: [f32; D_MODEL],
    lora_hidden: [f32; MAX_LORA_RANK],
}

impl Default for TimeMixerScratch {
    fn default() -> Self {
        Self {
            x: [0.0; D_MODEL],
            mixed: [[0.0; D_MODEL]; TIME_MIX_INPUTS],
            r: [0.0; D_MODEL],
            k: [0.0; D_MODEL],
            v: [0.0; D_MODEL],
            k_scale: [0.0; HEADS],
            v_scale: [0.0; HEADS],
            a: [0.0; D_MODEL],
            g: [0.0; D_MODEL],
            w: [0.0; D_MODEL],
            k_deformed: [0.0; D_MODEL],
            timestep_out: [0.0; D_MODEL],
            temp: [0.0; D_MODEL],
            lora_hidden: [0.0; MAX_LORA_RANK],
        }
    }
}

impl TimeMixer {
    fn load(weights: &WeightMap, module_id: usize, layer_id: usize) -> io::Result<Self> {
        let prefix = format!("rwkv_modules.{module_id}.blocks.{layer_id}.time_mixer");
        Ok(Self {
            layer_id,
            layer_norm: weights.layer_norm(&format!("{prefix}.layer_norm"), D_MODEL, 1e-5)?,
            rkvdag_lerp: weights.values(
                &format!("{prefix}.rkvdag_lerp"),
                &[TIME_MIX_INPUTS, 1, 1, D_MODEL],
            )?,
            bonus: weights.values(&format!("{prefix}.bonus"), &[1, 1, HEADS, HEAD_SIZE])?,
            w_r: weights.linear(&format!("{prefix}.W_r"), D_MODEL, D_MODEL, false)?,
            w_k: weights.linear(&format!("{prefix}.W_k"), D_MODEL, D_MODEL, false)?,
            w_v: weights.linear(&format!("{prefix}.W_v"), D_MODEL, D_MODEL, false)?,
            w_o: weights.linear(&format!("{prefix}.W_o"), D_MODEL, D_MODEL, false)?,
            k_scale_linear: weights.linear(
                &format!("{prefix}.k_scale_linear"),
                D_MODEL,
                HEADS,
                true,
            )?,
            v_scale_linear: weights.linear(
                &format!("{prefix}.v_scale_linear"),
                D_MODEL,
                HEADS,
                true,
            )?,
            v_lora: if layer_id == 0 {
                LoraSimple::zero(2)
            } else {
                LoraSimple::load(weights, &format!("{prefix}.v_lora_simple"), 2)?
            },
            a_lora: LoraSimple::load(weights, &format!("{prefix}.a_lora_simple"), 4)?,
            d_lora: LoraSimple::load(weights, &format!("{prefix}.d_lora_mlp"), 4)?,
            lora_a_g: weights.linear(&format!("{prefix}.lora_A_g"), D_MODEL, 4, false)?,
            lora_b_g: weights.linear(&format!("{prefix}.lora_B_g"), 4, D_MODEL, false)?,
            out_group_norm: weights.group_norm(
                &format!("{prefix}.out_group_norm"),
                HEADS,
                D_MODEL,
                64e-5,
            )?,
        })
    }

    fn run(
        &self,
        input: &[f32],
        v0: &mut [f32; D_MODEL],
        state: Option<&TimeState>,
        scratch: &mut TimeMixerScratch,
    ) -> (Vec<f32>, TimeState) {
        let mut out = vec![0.0; D_MODEL];
        let mut next = TimeState {
            x_shift: vec![0.0; D_MODEL],
            matrix: vec![0.0; HEADS * HEAD_SIZE * HEAD_SIZE],
        };
        self.run_into(input, v0, state, &mut out, scratch, Some(&mut next));
        (out, next)
    }

    /// Answers write the normalized input and recurrence into the next
    /// state. Queries use scratch only and keep no new matrix.
    fn run_into(
        &self,
        input: &[f32],
        v0: &mut [f32; D_MODEL],
        state: Option<&TimeState>,
        out: &mut [f32],
        scratch: &mut TimeMixerScratch,
        next: Option<&mut TimeState>,
    ) {
        let TimeMixerScratch {
            x,
            mixed,
            r,
            k,
            v,
            k_scale,
            v_scale,
            a,
            g,
            w,
            k_deformed,
            timestep_out,
            temp,
            lora_hidden,
        } = scratch;

        let (x, next_matrix) = match next {
            Some(next) => (next.x_shift.as_mut_slice(), Some(next.matrix.as_mut_slice())),
            None => (x.as_mut_slice(), None),
        };
        self.layer_norm.apply_into(input, x);
        let x_shift = state.map_or(&x[..], |state| state.x_shift.as_slice());
        for (mix_id, mixed_row) in mixed.iter_mut().enumerate() {
            let lerp_offset = mix_id * D_MODEL;
            for channel in 0..D_MODEL {
                mixed_row[channel] = lerp(
                    x[channel],
                    x_shift[channel],
                    self.rkvdag_lerp[lerp_offset + channel],
                );
            }
        }

        self.w_r.apply_into(&mixed[0], r);
        self.w_k.apply_into(&mixed[1], k);
        self.k_scale_linear.apply_into(&mixed[6], k_scale);
        sigmoid_in_place(k_scale);
        self.v_scale_linear.apply_into(&mixed[7], v_scale);
        sigmoid_in_place(v_scale);

        if self.layer_id == 0 {
            self.w_v.apply_into(&mixed[2], v);
            v0.copy_from_slice(v);
        } else {
            self.v_lora.apply_sigmoid_into(&mixed[2], lora_hidden, v);
            self.w_v.apply_into(&mixed[2], temp);
            for channel in 0..D_MODEL {
                v[channel] = lerp(temp[channel], v0[channel], v[channel]);
            }
        }

        self.a_lora.apply_sigmoid_into(&mixed[4], lora_hidden, a);
        let gate_hidden = &mut lora_hidden[..self.lora_a_g.output];
        self.lora_a_g.apply_into(&mixed[5], gate_hidden);
        sigmoid_in_place(gate_hidden);
        self.lora_b_g.apply_into(gate_hidden, g);

        self.d_lora.apply_tanh_into(&mixed[3], lora_hidden, w);
        decay_in_place(w, temp);

        normalize_heads_in_place(k);
        for head in 0..HEADS {
            for index in 0..HEAD_SIZE {
                k[head * HEAD_SIZE + index] *= k_scale[head];
            }
        }

        normalize_heads_in_place(v);
        for head in 0..HEADS {
            for index in 0..HEAD_SIZE {
                v[head * HEAD_SIZE + index] *= v_scale[head];
            }
        }

        k_deformed.copy_from_slice(k);
        for channel in 0..D_MODEL {
            k[channel] *= a[channel];
        }

        // An answer starts a stream that has no state from a zero matrix; a
        // query of one has no matrix to read.
        let matrix = match (state, &next_matrix) {
            (Some(state), _) => Some(state.matrix.as_slice()),
            (None, Some(_)) => Some(&NO_MATRIX[..]),
            (None, None) => None,
        };
        single_timestep(r, k, v, w, a, k_deformed, matrix, timestep_out, next_matrix);
        self.out_group_norm.apply_into(timestep_out, temp);

        for head in 0..HEADS {
            let base = head * HEAD_SIZE;
            let mut bonus_scale = 0.0;
            for index in 0..HEAD_SIZE {
                bonus_scale += r[base + index] * self.bonus[base + index] * k[base + index];
            }
            for index in 0..HEAD_SIZE {
                let channel = base + index;
                temp[channel] = g[channel] * (temp[channel] + bonus_scale * v[channel]);
            }
        }

        self.w_o.apply_into(temp, out);
        for channel in 0..D_MODEL {
            out[channel] += input[channel];
        }
    }
}

#[derive(Clone)]
struct TimeState {
    x_shift: Vec<f32>,
    /// Each head's recurrence matrix, column after column.
    matrix: Vec<f32>,
}

struct ChannelMixer {
    layer_norm: Norm,
    lerp_k: Vec<f32>,
    w_k: Linear,
    w_v: Linear,
}

struct ChannelMixerQueryScratch {
    x: [f32; D_MODEL],
    mixed: [f32; D_MODEL],
    hidden: [f32; MAX_CHANNEL_MIXER_DIM],
    projected: [f32; D_MODEL],
}

impl Default for ChannelMixerQueryScratch {
    fn default() -> Self {
        Self {
            x: [0.0; D_MODEL],
            mixed: [0.0; D_MODEL],
            hidden: [0.0; MAX_CHANNEL_MIXER_DIM],
            projected: [0.0; D_MODEL],
        }
    }
}

impl ChannelMixer {
    fn load(weights: &WeightMap, module_id: usize, layer_id: usize) -> io::Result<Self> {
        let channel_dim = CHANNEL_MIXER_DIMS[module_id];
        let prefix = format!("rwkv_modules.{module_id}.blocks.{layer_id}.channel_mixer");
        Ok(Self {
            layer_norm: weights.layer_norm(&format!("{prefix}.layer_norm"), D_MODEL, 1e-5)?,
            lerp_k: weights.values(&format!("{prefix}.lerp_k"), &[1, 1, D_MODEL])?,
            w_k: weights.linear(&format!("{prefix}.W_k"), D_MODEL, channel_dim, false)?,
            w_v: weights.linear(&format!("{prefix}.W_v"), channel_dim, D_MODEL, false)?,
        })
    }

    fn run(&self, input: &[f32], state: Option<&Vec<f32>>) -> (Vec<f32>, Vec<f32>) {
        let x = self.layer_norm.apply(input);
        let x_shift = state.map_or(x.as_slice(), |state| state.as_slice());
        let out = self.mix_value(&x, x_shift, input);
        (out, x)
    }

    /// `x` must already be layer-normed; `x_shift` is the previous
    /// timestep's normed input for this stream (or `x` itself when the stream
    /// has no state yet); `input` is the un-normed layer input used for the
    /// residual add.
    fn mix_value(&self, x: &[f32], x_shift: &[f32], input: &[f32]) -> Vec<f32> {
        let mut mixed = [0.0; D_MODEL];
        for channel in 0..D_MODEL {
            mixed[channel] = lerp(x[channel], x_shift[channel], self.lerp_k[channel]);
        }

        let mut k = self.w_k.apply(&mixed);
        for value in &mut k {
            *value = value.max(0.0).powi(2);
        }
        let mut out = self.w_v.apply(&k);
        for channel in 0..D_MODEL {
            out[channel] += input[channel];
        }
        out
    }

    fn run_query_into(
        &self,
        input: &[f32],
        state: Option<&[f32]>,
        out: &mut [f32; D_MODEL],
        scratch: &mut ChannelMixerQueryScratch,
    ) {
        self.layer_norm.apply_into(input, &mut scratch.x);
        let x_shift = state.unwrap_or(&scratch.x);
        for (channel, mixed) in scratch.mixed.iter_mut().enumerate() {
            *mixed = lerp(scratch.x[channel], x_shift[channel], self.lerp_k[channel]);
        }

        let hidden = &mut scratch.hidden[..self.w_k.output];
        self.w_k.apply_into(&scratch.mixed, hidden);
        for value in hidden.iter_mut() {
            *value = value.max(0.0).powi(2);
        }
        self.w_v.apply_into(hidden, &mut scratch.projected);
        for channel in 0..D_MODEL {
            out[channel] = input[channel] + scratch.projected[channel];
        }
    }
}

struct LoraSimple {
    a: Linear,
    b: Linear,
}

impl LoraSimple {
    fn zero(rank: usize) -> Self {
        let linear = |input, output, bias| Linear {
            input,
            output,
            weight_by_input: vec![0.0; input * output],
            bias: if bias { Some(vec![0.0; output]) } else { None },
        };
        Self {
            a: linear(D_MODEL, rank, false),
            b: linear(rank, D_MODEL, true),
        }
    }

    fn load(weights: &WeightMap, prefix: &str, rank: usize) -> io::Result<Self> {
        Ok(Self {
            a: weights.linear(&format!("{prefix}.A"), D_MODEL, rank, false)?,
            b: weights.linear(&format!("{prefix}.B_and_lamb"), rank, D_MODEL, true)?,
        })
    }

    fn apply_sigmoid_into(&self, input: &[f32], hidden: &mut [f32], out: &mut [f32]) {
        let hidden = &mut hidden[..self.a.output];
        self.a.apply_into(input, hidden);
        self.b.apply_into(hidden, out);
        sigmoid_in_place(out);
    }

    fn apply_tanh_into(&self, input: &[f32], hidden: &mut [f32], out: &mut [f32]) {
        let hidden = &mut hidden[..self.a.output];
        self.a.apply_into(input, hidden);
        for value in hidden.iter_mut() {
            *value = value.tanh();
        }
        self.b.apply_into(hidden, out);
    }
}

pub(super) struct Linear {
    pub(super) input: usize,
    pub(super) output: usize,
    pub(super) weight_by_input: Vec<f32>,
    pub(super) bias: Option<Vec<f32>>,
}

impl Linear {
    fn apply(&self, input: &[f32]) -> Vec<f32> {
        let mut out = vec![0.0; self.output];
        self.apply_into(input, &mut out);
        out
    }

    fn apply_into(&self, input: &[f32], out: &mut [f32]) {
        debug_assert_eq!(input.len(), self.input);
        debug_assert_eq!(out.len(), self.output);
        if let Some(bias) = &self.bias {
            out.copy_from_slice(bias);
        } else {
            out.fill(0.0);
        }

        // Specialize once per projection. Even the rank-2 and rank-4 columns
        // have a fixed width, and every output still sums in input order.
        // The sums run in a local array, which stays in registers; adding
        // into `out` itself would send every product through memory.
        match self.output {
            2 => self.accumulate::<2>(input, out),
            4 => self.accumulate::<4>(input, out),
            D_MODEL => self.accumulate::<D_MODEL>(input, out),
            HEAD_DIM => self.accumulate::<HEAD_DIM>(input, out),
            _ => unreachable!("unsupported SM98 projection width"),
        }
    }

    fn accumulate<const N: usize>(&self, input: &[f32], out: &mut [f32]) {
        let (columns, tail) = self.weight_by_input.as_chunks::<N>();
        debug_assert!(tail.is_empty());
        debug_assert_eq!(columns.len(), input.len());
        let out: &mut [f32; N] = (&mut out[..N]).try_into().expect("N outputs");
        let mut sums = *out;
        for (&scale, column) in input.iter().zip(columns) {
            if scale == 0.0 {
                continue;
            }
            for (sum, weight) in sums.iter_mut().zip(column) {
                *sum += weight * scale;
            }
        }
        *out = sums;
    }
}

pub(super) struct Norm {
    pub(super) groups: usize,
    pub(super) dim: usize,
    pub(super) eps: f32,
    pub(super) weight: Vec<f32>,
    pub(super) bias: Vec<f32>,
}

impl Norm {
    fn apply(&self, input: &[f32]) -> Vec<f32> {
        let mut out = vec![0.0; self.dim];
        self.apply_into(input, &mut out);
        out
    }

    fn apply_into(&self, input: &[f32], out: &mut [f32]) {
        debug_assert_eq!(input.len(), self.dim);
        debug_assert_eq!(out.len(), self.dim);
        let group_size = self.dim / self.groups;

        for group in 0..self.groups {
            let start = group * group_size;
            let end = start + group_size;
            let values = &input[start..end];
            let mean = values.iter().sum::<f32>() / group_size as f32;
            let variance = values
                .iter()
                .map(|value| {
                    let diff = value - mean;
                    diff * diff
                })
                .sum::<f32>()
                / group_size as f32;
            let scale = (variance + self.eps).sqrt().recip();
            for index in start..end {
                out[index] = (input[index] - mean) * scale * self.weight[index] + self.bias[index];
            }
        }
    }
}

const MATRIX_SIZE: usize = HEAD_SIZE * HEAD_SIZE;
const NO_MATRIX: [f32; HEADS * MATRIX_SIZE] = [0.0; HEADS * MATRIX_SIZE];
/// Where `Iterator::sum` starts an `f32` sum.
const SUM_START: f32 = -0.0;

/// One step of every head's recurrence: `out` from `state`, and the
/// matrices that follow it into `next_state` when there is one. A head
/// without `state` reads zeros and has no product with the key to take.
#[allow(clippy::too_many_arguments)]
fn single_timestep(
    r: &[f32],
    k: &[f32],
    v: &[f32],
    w: &[f32],
    a: &[f32],
    k_deformed: &[f32],
    state: Option<&[f32]>,
    out: &mut [f32],
    mut next_state: Option<&mut [f32]>,
) {
    debug_assert_eq!(out.len(), D_MODEL);
    debug_assert!(state.is_none_or(|state| state.len() == HEADS * MATRIX_SIZE));
    let heads = |values| <[f32]>::as_chunks::<HEAD_SIZE>(values).0;
    let (r, k, v) = (heads(r), heads(k), heads(v));
    let (w, a, k_deformed) = (heads(w), heads(a), heads(k_deformed));
    for (head, out) in out.as_chunks_mut::<HEAD_SIZE>().0.iter_mut().enumerate() {
        let state = state.map(|state| &state.as_chunks::<MATRIX_SIZE>().0[head]);
        let next_state = next_state
            .as_deref_mut()
            .map(|next| &mut next.as_chunks_mut::<MATRIX_SIZE>().0[head]);
        recurrence_head(
            &r[head],
            &k[head],
            &v[head],
            &w[head],
            &a[head],
            &k_deformed[head],
            state,
            out,
            next_state,
        );
    }
}

/// One head. Its matrix is stored by column, so each loop below runs down
/// a column for all rows at once, and every row still adds its products in
/// column order, as a dot product along the row does.
#[allow(clippy::too_many_arguments)]
fn recurrence_head(
    r: &[f32; HEAD_SIZE],
    k: &[f32; HEAD_SIZE],
    v: &[f32; HEAD_SIZE],
    w: &[f32; HEAD_SIZE],
    a: &[f32; HEAD_SIZE],
    k_deformed: &[f32; HEAD_SIZE],
    state: Option<&[f32; MATRIX_SIZE]>,
    out: &mut [f32; HEAD_SIZE],
    mut next_state: Option<&mut [f32; MATRIX_SIZE]>,
) {
    type Rows = [f32; HEAD_SIZE];
    let columns = state.map(|state| state.as_chunks::<HEAD_SIZE>().0);
    let v: Rows = *v;

    // each row of the matrix times the key
    let mut state_dot_k: Rows = [0.0; HEAD_SIZE];
    if let Some(columns) = columns {
        state_dot_k = [SUM_START; HEAD_SIZE];
        for (old, key) in columns.iter().zip(k_deformed) {
            for row in 0..HEAD_SIZE {
                state_dot_k[row] += old[row] * key;
            }
        }
    }

    // each row of the next matrix times the receptance
    let mut sums: Rows = [SUM_START; HEAD_SIZE];
    for column in 0..HEAD_SIZE {
        let old: Rows = columns.map_or([0.0; HEAD_SIZE], |columns| columns[column]);
        let mut next: Rows = [0.0; HEAD_SIZE];
        for row in 0..HEAD_SIZE {
            next[row] = old[row] * w[column] - state_dot_k[row] * a[column] * k_deformed[column]
                + v[row] * k[column];
        }
        for row in 0..HEAD_SIZE {
            sums[row] += next[row] * r[column];
        }
        if let Some(next_state) = next_state.as_deref_mut() {
            next_state.as_chunks_mut::<HEAD_SIZE>().0[column] = next;
        }
    }
    *out = sums;
}

fn normalize_heads_in_place(values: &mut [f32]) {
    for head in 0..HEADS {
        let start = head * HEAD_SIZE;
        let end = start + HEAD_SIZE;
        let norm = values[start..end]
            .iter()
            .map(|value| value * value)
            .sum::<f32>()
            .sqrt()
            .max(1e-12);
        for value in &mut values[start..end] {
            *value /= norm;
        }
    }
}

fn softmax_into(input: &[f32], out: &mut [f32]) {
    debug_assert_eq!(input.len(), out.len());
    let max = input
        .iter()
        .copied()
        .fold(f32::NEG_INFINITY, |a, b| a.max(b));
    for (output, value) in out.iter_mut().zip(input) {
        *output = *value - max;
    }
    exp_in_place(out);
    let sum = out.iter().sum::<f32>();
    for value in out {
        *value /= sum;
    }
}

/// The logistic function of each value, by way of `e` to its negative
/// magnitude, which cannot overflow. The exponentials are taken together.
fn sigmoid_in_place(values: &mut [f32]) {
    let mut exps = [0.0; HEAD_DIM];
    let exps = &mut exps[..values.len()];
    for (exp, value) in exps.iter_mut().zip(values.iter()) {
        *exp = if *value >= 0.0 { -*value } else { *value };
    }
    exp_in_place(exps);
    for (value, exp) in values.iter_mut().zip(exps.iter()) {
        *value = if *value >= 0.0 {
            1.0 / (1.0 + exp)
        } else {
            exp / (1.0 + exp)
        };
    }
}

/// Each channel's decay `d` to its weight, `exp(-exp(-0.5 - softplus(-d)))`,
/// three exponentials taken a slice at a time. `exps` is scratch.
fn decay_in_place(values: &mut [f32; D_MODEL], exps: &mut [f32; D_MODEL]) {
    for (exp, value) in exps.iter_mut().zip(values.iter()) {
        *exp = -*value;
    }
    exp_in_place(exps);
    for (value, exp) in values.iter_mut().zip(exps.iter()) {
        let negated = -*value;
        let softplus = if negated > 20.0 {
            negated
        } else if negated < -20.0 {
            *exp
        } else {
            exp.ln_1p()
        };
        *value = -0.5 - softplus;
    }
    exp_in_place(values);
    for value in values.iter_mut() {
        *value = -*value;
    }
    exp_in_place(values);
}

fn silu_in_place(values: &mut [f32]) {
    let mut gates = [0.0; HEAD_DIM];
    let gates = &mut gates[..values.len()];
    gates.copy_from_slice(values);
    sigmoid_in_place(gates);
    for (value, gate) in values.iter_mut().zip(gates.iter()) {
        *value *= gate;
    }
}

fn relu_in_place(values: &mut [f32]) {
    for value in values {
        *value = value.max(0.0);
    }
}

fn lerp(start: f32, end: f32, weight: f32) -> f32 {
    start + weight * (end - start)
}
