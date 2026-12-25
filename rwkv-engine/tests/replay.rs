//! An engine kept across predictions against fresh ones: whatever it
//! replayed before, its output is that of a replay from a fresh state, and
//! an input that only adds answers costs just the added ones.
//!
//! Needs RWKV_WEIGHTS, the weights.bin of tools/build-rwkv-artifact.

use rwkv_engine::seer;
use rwkv_engine::Engine;
use serde_json::json;
use serde_json::Value;

const MINUTE: i64 = 60_000;

fn weights() -> Vec<u8> {
    let path = std::env::var("RWKV_WEIGHTS")
        .expect("RWKV_WEIGHTS: path to weights.bin from tools/build-rwkv-artifact");
    std::fs::read(path).expect("read weights")
}

fn fresh() -> seer::Replay {
    seer::Replay::new(Engine::load(&weights()).expect("load weights"))
}

/// The fixture revlog's events, in answer order.
fn events() -> Vec<Value> {
    let revlog: Value =
        serde_json::from_str(include_str!("fixtures/revlog.json")).expect("revlog json");
    revlog["events"].as_array().expect("events").clone()
}

/// Engine input: `events`, queried `after` ms past the newest answer.
fn input_at(events: &[Value], after: i64) -> Vec<u8> {
    let newest = events
        .iter()
        .map(|event| event["answered_at"].as_i64().expect("answered_at"))
        .max()
        .expect("an answer");
    serde_json::to_vec(&json!({ "now_ms": newest + after, "events": events })).expect("json")
}

fn input(events: &[Value]) -> Vec<u8> {
    input_at(events, MINUTE)
}

/// The engine output for `input`, as text.
fn scores(replay: &mut seer::Replay, input: &[u8]) -> String {
    String::from_utf8(replay.predict(input).expect("predict")).expect("utf-8")
}

/// How many answers `replay` adds to reach the replay of `input`; it adds
/// them.
fn needs(replay: &mut seer::Replay, input: &[u8]) -> usize {
    let input: seer::Input = serde_json::from_slice(input).expect("input");
    replay.replay(seer::plan(&input).expect("plan").answers)
}

#[test]
fn an_engine_fed_review_after_review_predicts_what_a_fresh_one_does() {
    let events = events();
    let mut kept = fresh();
    for n in [200, 201, 202, 230, events.len()] {
        let input = input(&events[..n]);
        assert_eq!(
            scores(&mut kept, &input),
            scores(&mut fresh(), &input),
            "{n} answers"
        );
    }
}

#[test]
fn a_new_answer_replays_only_itself() {
    let events = events();
    let mut kept = fresh();
    scores(&mut kept, &input(&events[..200]));
    assert_eq!(needs(&mut kept, &input(&events[..201])), 1);
    scores(&mut kept, &input(&events[..230]));
    assert_eq!(needs(&mut kept, &input(&events)), events.len() - 230);
}

#[test]
fn a_later_query_with_no_new_answer_replays_none() {
    let events = events();
    let later = input_at(&events, 15 * MINUTE);
    let mut kept = fresh();
    let first = scores(&mut kept, &input(&events));
    assert_eq!(scores(&mut kept, &input(&events)), first);
    assert_eq!(scores(&mut kept, &later), scores(&mut fresh(), &later));
    assert_eq!(needs(&mut kept, &later), 0);
}

#[test]
fn an_input_that_does_not_extend_the_last_replay_replays_from_a_fresh_state() {
    let events = events();
    let card = |event: &Value| ["owner", "stack", "item"].map(|key| event[key].clone());
    let deleted: Vec<Value> = events
        .iter()
        .filter(|event| card(event) != card(&events[0]))
        .cloned()
        .collect();
    let gap: Vec<Value> = [&events[..100], &events[101..]].concat();
    let shorter = &events[..events.len() - 5];
    let mut regraded = events.clone();
    regraded[5]["grade"] = json!(match events[5]["grade"].as_str() {
        Some("easy") => "hard",
        _ => "easy",
    });
    let cases = [
        ("a card deleted", &events[..], &deleted[..]),
        ("an answer before the newest held", &gap[..], &events[..]),
        ("an earlier answer regraded", &events[..], &regraded[..]),
        ("fewer answers than held", &events[..], shorter),
    ];
    for (name, before, after) in cases {
        let after = input(after);
        let mut kept = fresh();
        scores(&mut kept, &input(before));
        assert_eq!(
            scores(&mut kept, &after),
            scores(&mut fresh(), &after),
            "{name}"
        );
        let mut kept = fresh();
        scores(&mut kept, &input(before));
        assert_eq!(
            needs(&mut kept, &after),
            needs(&mut fresh(), &after),
            "{name}"
        );
    }
}

#[test]
fn a_rejected_input_leaves_the_last_replay() {
    let events = events();
    let n = events.len() - 1;
    let mut kept = fresh();
    scores(&mut kept, &input(&events[..n]));
    // a second learning start for a card, which `plan` rejects
    let at = events[n - 1]["answered_at"].as_i64().expect("answered_at") + MINUTE;
    let mut restart = events[0].clone();
    restart["id"] = json!(10_000);
    restart["kind"] = json!("learn");
    restart["shown_at"] = json!(at - 5_000);
    restart["answered_at"] = json!(at);
    let rejected = [&events[..n], std::slice::from_ref(&restart)].concat();
    assert!(kept.predict(&input(&rejected)).is_err());
    let resumed = input(&events);
    assert_eq!(needs(&mut kept, &resumed), 1);
    assert_eq!(
        scores(&mut kept, &resumed),
        scores(&mut fresh(), &resumed),
        "a rejected restart must not change recall after the next valid answer"
    );
}

#[test]
fn prediction_rejects_nonfinite_recall_instead_of_emitting_null() {
    let mut weights = weights();
    // The int8 projection has four row scales followed by 128 codes per row.
    // All weights are finite, but summing the first logit overflows.
    let name = b"p_linear.weight";
    let start = weights.windows(name.len()).position(|w| w == name).unwrap();
    let scales = start + name.len() + 2 + 2 * 4; // encoding, rank, dimensions
    weights[scales..scales + 4].copy_from_slice(&f32::MAX.to_le_bytes());
    let codes = scales + 4 * 4;
    weights[codes..codes + 128].fill(1);
    let mut replay = seer::Replay::new(Engine::load(&weights).expect("finite weights"));
    if let Ok(output) = replay.predict(&input(&events()[..1])) {
        panic!("invalid prediction: {}", String::from_utf8_lossy(&output));
    }
}
