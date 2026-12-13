//! Maps the %seer revlog (RWKV.md, "Loader") onto the inputs the model was
//! trained on: Anki revlog rows replayed in answer order.

use std::collections::HashMap;

use serde::Deserialize;
use serde::Serialize;

use crate::Engine;
use crate::ReviewInput;

const SECONDS_PER_DAY: i64 = 86_400;
/// Anki's default day rollover, 4:00. The scry carries no time zone, so
/// days roll over at 04:00 UTC.
const ROLLOVER_SECONDS: i64 = 4 * 3_600;
/// Anki caps a revlog answer time at the default maximum answer time, 60 s.
const MAX_DURATION_MILLIS: i64 = 60_000;
/// One deck preset: %seer has no presets.
const PRESET_ID: i64 = 1;

#[derive(Deserialize)]
pub struct Input {
    pub now_ms: i64,
    pub events: Vec<Event>,
}

#[derive(Deserialize)]
pub struct Event {
    pub id: u64,
    pub owner: String,
    pub stack: String,
    pub item: String,
    pub grade: Grade,
    pub kind: Kind,
    pub shown_at: i64,
    pub answered_at: i64,
}

#[derive(Clone, Copy, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Grade {
    Again,
    Hard,
    Good,
    Easy,
}

#[derive(Clone, Copy, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Kind {
    Learn,
    Review,
    Relearn,
    Manual,
}

#[derive(Serialize)]
pub struct Prediction<'a> {
    pub owner: &'a str,
    pub stack: &'a str,
    pub item: &'a str,
    pub r: f32,
}

/// The replay: answers in order, then one query per card at `now_ms`.
pub struct Plan<'a> {
    pub answers: Vec<ReviewInput>,
    pub queries: Vec<ReviewInput>,
    pub cards: Vec<&'a Event>,
    /// Only from `show_time_plan`: per answer, the live query the loader
    /// would have sent for its card at `shown_at`, from the card's history
    /// before that answer; `None` for a card's first answer, which has no
    /// prediction.
    pub shown: Vec<Option<ReviewInput>>,
}

struct CardHistory {
    id: i64,
    deck: i64,
    last_answered_at: i64,
    reviewed: bool,
    /// Has left %seer's sub-day steps: some answer moved it to box 2 or
    /// later, a one-day interval or more. Until then the card is in Anki's
    /// learning state, whatever the desk logs its box-1 answers as
    /// (`next-box`: `again` goes to box 0, `easy` from box 0 to box 2,
    /// anything else one box up; box 0 waits 5 s, box 1 15 min).
    graduated: bool,
}

impl CardHistory {
    /// The fork's live query for the card at `now_ms` (scheduler/rwkv.rs,
    /// `rwkv_review_input_state`): elapsed seconds since the last answer,
    /// and scheduler days except in the learning state, which leaves days
    /// unset so the model counts whole days of seconds.
    fn query(&self, now_ms: i64) -> ReviewInput {
        ReviewInput {
            card_id: self.id,
            note_id: Some(self.id),
            deck_id: Some(self.deck),
            preset_id: Some(PRESET_ID),
            is_query: true,
            ease: None,
            duration_millis: None,
            card_type: None,
            day_offset: Some(day(now_ms)),
            current_elapsed_days: self
                .graduated
                .then(|| (day(now_ms) - day(self.last_answered_at)).max(0)),
            current_elapsed_seconds: Some(elapsed_seconds(self.last_answered_at, now_ms)),
        }
    }
}

fn elapsed_seconds(start_ms: i64, end_ms: i64) -> i64 {
    if end_ms <= start_ms {
        return 0;
    }
    // The full timestamp span fits in i64 seconds, but not i64 milliseconds.
    (end_ms.abs_diff(start_ms) / 1_000) as i64
}

fn day(ms: i64) -> i64 {
    (ms.div_euclid(1_000) - ROLLOVER_SECONDS).div_euclid(SECONDS_PER_DAY)
}

/// The RWKV dataset state of an answer (fork docs/rwkv.MD, "Review Type
/// Contract"). %seer marks every answer after the first on a card that is
/// not in review as `relearn`; before the card's first review that is
/// Anki's later learning answer.
fn dataset_state(kind: Kind, reviewed: bool) -> i64 {
    match kind {
        Kind::Learn => 0,
        Kind::Relearn if !reviewed => 1,
        Kind::Review => 2,
        Kind::Relearn => 3,
        Kind::Manual => 5,
    }
}

/// The replay of `input`. Each card's answers must be one incarnation:
/// a `learn` answer, the fork's learning start, only as the card's first
/// answer, as the scry sends them (RWKV.md, "Replay"). A second learning
/// start would add a second creation sentinel to the card's cumulative
/// elapsed time, outside the model's input domain.
pub fn plan(input: &Input) -> Result<Plan<'_>, String> {
    walk(input, false)
}

/// `plan` with `shown` filled in, for the show-time parity check.
pub fn show_time_plan(input: &Input) -> Result<Plan<'_>, String> {
    walk(input, true)
}

fn walk(input: &Input, show_times: bool) -> Result<Plan<'_>, String> {
    let mut order: Vec<&Event> = input.events.iter().collect();
    order.sort_by_key(|event| (event.answered_at, event.id));
    // A query day before the last replayed day puts the model's day-offset
    // input outside its domain, and every card can come out the same.
    if let Some(last) = order.last().filter(|last| input.now_ms < last.answered_at) {
        return Err(format!(
            "now_ms {} is before revlog id {}, answered at {}",
            input.now_ms, last.id, last.answered_at
        ));
    }

    let mut cards: HashMap<(&str, &str, &str), CardHistory> = HashMap::new();
    let mut decks: HashMap<(&str, &str), i64> = HashMap::new();
    let mut card_events = Vec::new();
    let mut answers = Vec::with_capacity(order.len());
    let mut shown = Vec::new();

    for event in order {
        let next_deck = decks.len() as i64 + 1;
        let deck = *decks
            .entry((&event.owner, &event.stack))
            .or_insert(next_deck);
        let next_card = cards.len() as i64 + 1;
        let key = (
            event.owner.as_str(),
            event.stack.as_str(),
            event.item.as_str(),
        );
        let previous = cards.get(&key).map(|card| card.last_answered_at);
        if previous.is_some() && matches!(event.kind, Kind::Learn) {
            return Err(format!(
                "revlog id {}: `learn` after the card's first answer",
                event.id
            ));
        }
        let card = cards.entry(key).or_insert_with(|| {
            card_events.push(event);
            CardHistory {
                id: next_card,
                deck,
                last_answered_at: event.answered_at,
                reviewed: false,
                graduated: false,
            }
        });
        if show_times {
            shown.push(previous.map(|_| card.query(event.shown_at)));
        }
        let (elapsed_days, elapsed_seconds) = match previous {
            Some(previous) => (
                (day(event.answered_at) - day(previous)).max(0),
                elapsed_seconds(previous, event.answered_at),
            ),
            None => (-1, -1),
        };
        answers.push(ReviewInput {
            card_id: card.id,
            note_id: Some(card.id),
            deck_id: Some(card.deck),
            preset_id: Some(PRESET_ID),
            is_query: false,
            ease: Some(event.grade as u8 + 1),
            duration_millis: Some(
                event
                    .answered_at
                    .saturating_sub(event.shown_at)
                    .clamp(0, MAX_DURATION_MILLIS),
            ),
            card_type: Some(dataset_state(event.kind, card.reviewed)),
            day_offset: Some(day(event.answered_at)),
            current_elapsed_days: Some(elapsed_days),
            current_elapsed_seconds: Some(elapsed_seconds),
        });
        card.last_answered_at = event.answered_at;
        card.reviewed |= matches!(event.kind, Kind::Review);
        // `review` means the box was 1 or more, so anything but `again`
        // reaches box 2; from box 0 only `easy` does.
        card.graduated |= match (event.kind, event.grade) {
            (Kind::Review, grade) => !matches!(grade, Grade::Again),
            (Kind::Learn | Kind::Relearn, Grade::Easy) => true,
            _ => false,
        };
    }

    let queries = card_events
        .iter()
        .map(|event| {
            cards[&(
                event.owner.as_str(),
                event.stack.as_str(),
                event.item.as_str(),
            )]
                .query(input.now_ms)
        })
        .collect();

    Ok(Plan {
        answers,
        queries,
        cards: card_events,
        shown,
    })
}

/// An engine and the answers it holds: its state is their replay from a
/// fresh state, in order.
pub struct Replay {
    engine: Engine,
    answers: Vec<ReviewInput>,
}

impl Replay {
    /// `engine`, reset to a fresh state.
    pub fn new(mut engine: Engine) -> Self {
        engine.reset();
        Self {
            engine,
            answers: Vec::new(),
        }
    }

    /// Brings the engine to the replay of `answers` from a fresh state, and
    /// returns how many answers that took: when the answers it holds begin
    /// `answers`, only the rest; otherwise all of them, from a fresh state.
    pub fn replay(&mut self, answers: Vec<ReviewInput>) -> usize {
        let held = if answers.starts_with(&self.answers) {
            self.answers.len()
        } else {
            self.engine.reset();
            0
        };
        for answer in &answers[held..] {
            self.engine.answer(answer);
        }
        self.answers = answers;
        self.answers.len() - held
    }

    /// RWKV.md engine input JSON to output JSON: each card's recall after
    /// the replay of the input from a fresh state. An input that only adds
    /// answers after those of the last replay replays just the added ones.
    pub fn predict(&mut self, input: &[u8]) -> Result<Vec<u8>, String> {
        let input: Input = serde_json::from_slice(input).map_err(|err| err.to_string())?;
        let Plan {
            answers,
            queries,
            cards,
            ..
        } = plan(&input)?;
        self.replay(answers);
        let rs = self.engine.retrievability(&queries);
        let mut rows = Vec::with_capacity(cards.len());
        for (event, r) in cards.into_iter().zip(rs) {
            // serde_json would encode a nonfinite score as null.
            if !(0.0..=1.0).contains(&r) {
                return Err("invalid recall probability".to_owned());
            }
            rows.push(Prediction {
                owner: &event.owner,
                stack: &event.stack,
                item: &event.item,
                r,
            });
        }
        serde_json::to_vec(&rows).map_err(|err| err.to_string())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn input(now_ms: i64, events: serde_json::Value) -> Input {
        serde_json::from_value(serde_json::json!({ "now_ms": now_ms, "events": events }))
            .expect("input")
    }

    fn event(id: u64, item: &str, grade: &str, kind: &str, answered_at: i64) -> serde_json::Value {
        serde_json::json!({
            "id": id, "owner": "~zod", "stack": "s1", "item": item, "grade": grade,
            "kind": kind, "shown_at": answered_at - 5_000, "answered_at": answered_at,
        })
    }

    #[test]
    fn a_second_learning_start_for_one_card_is_rejected() {
        let t = 1_782_896_400_000;
        let retired = input(
            t + 600_000,
            serde_json::json!([
                event(0, "a", "good", "learn", t),
                event(1, "b", "easy", "learn", t + 60_000),
                event(2, "a", "again", "learn", t + 180_000),
            ]),
        );
        let err = plan(&retired).err().expect("rejected");
        assert!(err.contains("revlog id 2"), "{err}");
    }

    #[test]
    fn a_query_before_the_newest_answer_is_rejected() {
        let t = 1_782_896_400_000;
        let early = input(
            t - 1_000,
            serde_json::json!([event(0, "a", "good", "learn", t)]),
        );
        let err = plan(&early).err().expect("rejected");
        assert!(err.contains("before revlog id 0"), "{err}");
    }
}
