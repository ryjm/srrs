use rwkv_engine::Engine;

#[test]
fn missing_mixer_values_fail_at_load_time() {
    let path = std::env::var("RWKV_WEIGHTS").expect("path to weights.bin");
    let weights = std::fs::read(path).expect("read weights");
    for (tensor, elements) in [
        ("time_mixer.rkvdag_lerp", 8 * 64),
        ("time_mixer.bonus", 64),
        ("channel_mixer.lerp_k", 64),
    ] {
        // Give one active tensor a zero-width last dimension and remove its
        // f32 payload. The file is complete, but the layer cannot use it.
        let mut data = weights.clone();
        let name = format!("rwkv_modules.0.blocks.0.{tensor}");
        let offset = data
            .windows(name.len())
            .position(|w| w == name.as_bytes())
            .expect("active mixer tensor");
        let header = offset + name.len();
        assert_eq!(data[header], 0, "expected an unquantized tensor");
        let payload = header + 2 + 4 * usize::from(data[header + 1]);
        data[payload - 4..payload].fill(0);
        data.drain(payload..payload + 4 * elements);
        assert!(Engine::load(&data).is_err(), "accepted empty {tensor}");
    }
}
