//! The %seer adapter against model input rows written by hand from the
//! fork's rules (tests/fixtures/cases.json), not produced by `seer::plan`.
//! Needs no weights.

use rwkv_engine::seer;
use rwkv_engine::ReviewInput;
use serde::Deserialize;

#[derive(Deserialize)]
struct Case {
    name: String,
    input: seer::Input,
    answers: Vec<ReviewInput>,
    queries: Vec<ReviewInput>,
}

#[test]
fn the_adapter_emits_the_rows_the_fork_would() {
    let cases: Vec<Case> =
        serde_json::from_str(include_str!("fixtures/cases.json")).expect("cases json");
    for case in &cases {
        let plan = seer::plan(&case.input).unwrap_or_else(|err| panic!("{}: {err}", case.name));
        assert_eq!(plan.answers, case.answers, "{}: answers", case.name);
        assert_eq!(plan.queries, case.queries, "{}: queries", case.name);
    }
}

#[test]
fn timestamp_deltas_cover_the_full_millisecond_range() {
    let event = |id: u64, item: &str, kind: &str, shown_at: i64, answered_at: i64| {
        serde_json::json!({
            "id": id, "owner": "~zod", "stack": "s", "item": item,
            "kind": kind, "grade": "good", "shown_at": shown_at, "answered_at": answered_at,
        })
    };
    let input = serde_json::from_value(serde_json::json!({
        "now_ms": i64::MAX,
        "events": [
            event(1, "a", "learn", i64::MIN, i64::MIN),
            event(2, "b", "learn", i64::MAX, i64::MIN),
            event(3, "a", "review", i64::MIN, i64::MAX),
        ],
    }))
    .expect("input");
    let plan = seer::plan(&input).expect("plan");
    let full_span = Some(18_446_744_073_709_551);
    assert_eq!(plan.answers[1].duration_millis, Some(0));
    assert_eq!(plan.answers[2].duration_millis, Some(60_000));
    assert_eq!(plan.answers[2].current_elapsed_seconds, full_span);
    assert_eq!(plan.queries[1].current_elapsed_seconds, full_span);
}
