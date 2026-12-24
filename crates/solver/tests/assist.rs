use cubegin_solver::assist::*;
use serde_json::Value;
#[test]
fn legacy_certified_auxiliary_solutions() {
    let fixtures: Vec<Value> = serde_json::from_str(include_str!("fixtures/assist.json")).unwrap();
    for f in fixtures {
        let method = f["method"].as_str().unwrap();
        let event = METHODS.iter().find(|(_, m)| *m == method).unwrap().0;
        let algorithm = f["scramble"].as_str().unwrap();
        let result = solve_assist(event, &[method.into()], algorithm, &Default::default()).unwrap();
        assert_eq!(
            serde_json::to_value(&result[0]).unwrap(),
            f,
            "{event}/{method}"
        );
    }
}
#[test]
fn reject_invalid_requests() {
    assert!(solve_assist("222", &["cross".into()], "R", &Default::default()).is_err());
    assert!(solve_assist("333", &["cross".into()], "?", &Default::default()).is_err());
    assert!(
        solve_assist(
            "333",
            &["cross".into()],
            "R",
            &AssistOptions {
                targets: Some(vec!["bad".into()]),
                ..Default::default()
            }
        )
        .is_err()
    );
}

#[test]
fn roux_fixed_bottom_replays_four_left_blocks() {
    for bottom in ["D", "U", "L", "R", "F", "B"] {
        for scramble in [
            "",
            "R U F",
            "R' D2 F2 U L2 B2 D2 F2 U F2 U2 B D' B' F' L F2 D L2",
        ] {
            let result = solve_assist(
                "333",
                &["roux-s1".into()],
                scramble,
                &AssistOptions {
                    targets: Some(vec![format!("bottom:{bottom}")]),
                    ..Default::default()
                },
            )
            .unwrap();
            let mut sides = std::collections::HashSet::new();
            for item in &result[0].solutions {
                // Original faces now occupying U D L R F B after the returned setup.
                let mut map = ['U', 'D', 'L', 'R', 'F', 'B'];
                for turn in item.setup_rotation.split_whitespace() {
                    for _ in 0..match turn.as_bytes().get(1) {
                        Some(b'2') => 2,
                        Some(b'\'') => 3,
                        _ => 1,
                    } {
                        let [u, d, l, r, f, b] = map;
                        map = match turn.as_bytes()[0] {
                            b'x' => [f, b, l, r, d, u],
                            b'y' => [u, d, f, b, r, l],
                            b'z' => [l, r, d, u, f, b],
                            _ => panic!("bad rotation"),
                        };
                    }
                }
                assert_eq!(map[1].to_string(), bottom);
                assert_eq!(item.target, format!("{}{bottom}", map[2]));
                assert!(sides.insert(map[2]));
                let rotated: String = scramble
                    .chars()
                    .map(|c| {
                        map.iter()
                            .position(|&f| f == c)
                            .map_or(c, |i| b"UDLRFB"[i] as char)
                    })
                    .collect();
                let cube = cubegin_puzzle::Cube::default()
                    .apply(&rotated)
                    .unwrap()
                    .apply(&item.solution)
                    .unwrap();
                let stickers = cube.facelets();
                for (face, positions) in [
                    ('L', &[3, 4, 5, 6, 7, 8][..]),
                    ('D', &[0, 3, 6]),
                    ('F', &[3, 6]),
                    ('B', &[5, 8]),
                ] {
                    for pos in positions {
                        let index = "URFDLB".find(face).unwrap() * 9 + pos;
                        assert_eq!(
                            stickers.as_bytes()[index] as char,
                            face,
                            "{item:?} {scramble} {stickers}"
                        );
                    }
                }
            }
            assert_eq!(sides.len(), 4);
        }
    }
}
