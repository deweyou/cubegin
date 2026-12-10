use cubegin_playback::player::*;
#[test]
fn all_models_move_and_inverse() {
    for (event, algorithm) in [
        ("222", "R U F"),
        ("333", "M E S Rw x y2 z'"),
        ("444", "Rw U 3Fw"),
        ("555", "3Rw U M"),
        ("666", "3Rw U 4Fw"),
        ("777", "M 3Rw U"),
        ("pyram", "R U l b'"),
        ("skewb", "R U B"),
        ("fto", "U R BL BR"),
        ("minx", "R++ D-- U R F2'"),
        ("sq1", "(1,0) / (0,3) /"),
        ("clock", "UR3+ y2 U2- z R1+ x2 ALL5+"),
    ] {
        let inverse = cubegin_puzzle::events::inverse_event(event, algorithm).unwrap();
        let full = format!("{algorithm} {inverse}");
        let timeline = player_timeline(event, &full).unwrap();
        let frame = player_frame(event, &full, timeline.steps.len(), 0.).unwrap();
        for (a, b) in timeline.model["pieces"]
            .as_array()
            .unwrap()
            .iter()
            .zip(frame["pieces"].as_array().unwrap())
        {
            for axis in ["x", "y", "z"] {
                let delta =
                    a["position"][axis].as_f64().unwrap() - b["position"][axis].as_f64().unwrap();
                assert!(delta.abs() < 1e-8, "{event} {} {axis} {delta}", a["id"]);
            }
            let dot = ["x", "y", "z", "w"]
                .iter()
                .map(|k| {
                    a["orientation"][k].as_f64().unwrap() * b["orientation"][k].as_f64().unwrap()
                })
                .sum::<f64>()
                .abs();
            assert!((dot - 1.).abs() < 1e-8, "{event} {} {dot}", a["id"]);
        }
        assert!(
            player_svg(event, algorithm, 0, 0.5)
                .unwrap()
                .contains("<polygon")
        );
    }
}
#[test]
fn reject_invalid_seek_and_moves() {
    assert!(player_frame("333", "R", 2, 0.).is_err());
    assert!(player_frame("333", "R", 0, f64::NAN).is_err());
    assert!(player_timeline("sq1", "(2,0) /").is_err());
}

#[test]
fn cube_replay_shows_two_balanced_side_faces() {
    for event in ["222", "333", "444", "555", "666", "777", "333oh"] {
        let svg = player_svg(event, "", 0, 0.).unwrap();
        let face_width = |color: &str| {
            let fill = format!("fill=\"{color}\"");
            let xs = svg
                .split("<polygon points=\"")
                .skip(1)
                .filter(|polygon| polygon.contains(&fill))
                .flat_map(|polygon| polygon.split_once('"').unwrap().0.split_whitespace())
                .map(|point| point.split_once(',').unwrap().0.parse::<f64>().unwrap())
                .collect::<Vec<_>>();
            assert!(!xs.is_empty(), "{event}: missing face {color}");
            xs.iter().copied().fold(f64::NEG_INFINITY, f64::max)
                - xs.iter().copied().fold(f64::INFINITY, f64::min)
        };
        let width_ratio = face_width("#ff0000") / face_width("#00ff00");
        assert!(
            (0.85..1.18).contains(&width_ratio),
            "{event}: {width_ratio}"
        );
    }
}

#[test]
fn front_on_cube_replay_only_projects_front_stickers() {
    for (size, event) in (2..=7).zip(["222", "333", "444", "555", "666", "777"]) {
        let svg = player_svg_with_camera(
            event,
            "",
            0,
            0.,
            CameraOffset {
                yaw: -42_f64.to_radians(),
                pitch: -30_f64.to_radians(),
            },
        )
        .unwrap();
        assert_eq!(svg.matches("fill=\"#00ff00\"").count(), size * size);
        for color in ["#ffffff", "#ff0000", "#ffff00", "#ff8000", "#0000ff"] {
            assert!(!svg.contains(&format!("fill=\"{color}\"")));
        }
    }
}
