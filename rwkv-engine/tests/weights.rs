//! Decode failures in otherwise complete copies of the pinned SM98 model.

use rwkv_engine::Engine;

fn weights() -> Vec<u8> {
    let path = std::env::var("RWKV_WEIGHTS").expect("path to weights.bin");
    std::fs::read(path).expect("read weights")
}

#[test]
fn nonfinite_raw_weights_are_rejected() {
    let mut data = weights();
    // The last tensor in the pinned file is the f32 output bias.
    let last = data.len() - 4;
    for value in [f32::NAN, f32::INFINITY, f32::NEG_INFINITY] {
        data[last..].copy_from_slice(&value.to_le_bytes());
        assert!(Engine::load(&data).is_err(), "accepted {value} bias");
    }
}

#[test]
fn nonfinite_decoded_weights_are_rejected() {
    let mut data = weights();
    let name = b"p_linear.weight";
    let start = data.windows(name.len()).position(|w| w == name).unwrap();
    let scales = start + name.len() + 2 + 2 * 4; // encoding, rank, dimensions
    data[scales..scales + 4].copy_from_slice(&f32::MAX.to_le_bytes());
    data[scales + 4 * 4] = 2; // first code after the four row scales
    assert!(Engine::load(&data).is_err(), "accepted overflowing weight");
}
