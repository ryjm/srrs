use rwkv_engine::Engine;

// The element count fits usize on a 64-bit host, but the decoded f32 byte
// count does not. Neither checkpoint contains any tensor payload.
fn truncated_matrix(magic: &[u8], encoding: &[u8]) -> Vec<u8> {
    let mut data = magic.to_vec();
    data.extend(1_u32.to_le_bytes());
    data.extend(1_u16.to_le_bytes());
    data.push(b'w');
    data.extend_from_slice(encoding);
    data.push(2);
    data.extend(u32::MAX.to_le_bytes());
    data.extend(u32::MAX.to_le_bytes());
    data
}

#[test]
fn truncated_raw_matrix_returns_a_load_error() {
    let data = truncated_matrix(b"ARWKVWEIGHTS1", &[]);
    assert!(Engine::load(&data).is_err());
}

#[test]
fn truncated_quantized_matrix_returns_a_load_error() {
    let data = truncated_matrix(b"ARWKVWEIGHTS8PC1", &[1]);
    assert!(Engine::load(&data).is_err());
}
