use cubegin_puzzle::{
    PuzzleError,
    events::{EventState, scrambler},
};
use serde::Serialize;
use tnoodle_backend::{
    Scrambler,
    java::{JavaRandom, RandomSource},
};
#[derive(Debug, Serialize)]
pub struct EventScramble {
    pub event_id: String,
    pub algorithm: String,
    pub seed: u32,
    pub state: serde_json::Value,
}
fn single_event(event: &str) -> Result<Scrambler, PuzzleError> {
    if event == "333mbld" {
        return Err(PuzzleError::InvalidState(
            "multi-blind requires a batch cube count; use generate_multi_blind".into(),
        ));
    }
    scrambler(event)
}

/// Generate a practice scramble with fresh entropy for both state and search order.
pub fn random_event_algorithm(event: &str) -> Result<String, PuzzleError> {
    Ok(single_event(event)?.generate_scramble())
}

/// Seeded diagnostic generator. State generation policy is inherited from TNoodle;
/// this is not certification of the application for competition use.
pub fn generate_event(event: &str, seed: u32) -> Result<EventScramble, PuzzleError> {
    let generator = single_event(event)?;
    // Keep the state RNG unchanged. Mix adjacent diagnostic seeds independently
    // so that the first search move varies even in sequential batches.
    let search_seed = || JavaRandom::new(i64::from(seed)).next_long();
    let generator = match generator {
        Scrambler::Pyraminx(p) => Scrambler::Pyraminx(p.with_search_seed(search_seed())),
        Scrambler::Skewb(p) => Scrambler::Skewb(p.with_search_seed(search_seed())),
        other => other,
    };
    let mut rng = JavaRandom::new(i64::from(seed));
    let algorithm = generator.generate_wca_scramble(&mut rng);
    let state = EventState::solved(event)?.apply(&algorithm)?.data();
    Ok(EventScramble {
        event_id: event.into(),
        algorithm,
        seed,
        state,
    })
}
pub fn generate_multi_blind(seed: u32, count: u32) -> Result<Vec<EventScramble>, PuzzleError> {
    if !(2..=100).contains(&count) {
        return Err(PuzzleError::InvalidState(
            "multi-blind count must be 2..100".into(),
        ));
    }
    (0..count)
        .map(|i| {
            let mut item = generate_event("333bld", seed.wrapping_add(i))?;
            item.event_id = "333mbld".into();
            Ok(item)
        })
        .collect()
}
