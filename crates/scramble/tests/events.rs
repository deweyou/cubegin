use cubegin_puzzle::events::EventState;
use cubegin_scramble::events::{generate_event, random_event_algorithm};
use std::collections::HashSet;

#[test]
fn search_order_varies_without_losing_seed_replay() {
    for event in ["skewb", "pyram"] {
        let mut endings = HashSet::new();
        for seed in 0..64 {
            let scramble = generate_event(event, seed).unwrap();
            assert_eq!(
                generate_event(event, seed).unwrap().algorithm,
                scramble.algorithm
            );
            let moves: Vec<_> = scramble.algorithm.split_whitespace().collect();
            assert_eq!(
                moves
                    .iter()
                    .filter(|m| m.as_bytes()[0].is_ascii_uppercase())
                    .count(),
                11
            );
            endings.insert(moves[10].to_owned());
            let state = EventState::solved(event)
                .unwrap()
                .apply(&scramble.algorithm)
                .unwrap();
            assert_eq!(state.data(), scramble.state);
        }
        assert!(endings.len() > 1, "{event}: {endings:?}");
    }
}

#[test]
fn practice_uses_single_event_rules() {
    assert!(random_event_algorithm("333mbld").is_err());
    assert!(random_event_algorithm("unknown").is_err());
    for event in ["333", "333bld", "333fm", "skewb", "pyram", "sq1"] {
        let algorithm = random_event_algorithm(event).unwrap();
        let state = EventState::solved(event)
            .unwrap()
            .apply(&algorithm)
            .unwrap();
        assert!(!state.is_solved());
        if event == "sq1" {
            state.apply("/").unwrap();
        }
    }
}
