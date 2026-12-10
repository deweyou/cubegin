# Web SDK development

```ts
import {createWorkerClient} from 'cubegin/worker';
const client = createWorkerClient();
const s = await client.engine.generateEvent('fto', 42);
const image = await client.engine.evaluateEvent('fto', s.algorithm);
const solution = await client.engine.solveEvent('fto', s.algorithm);
const training = await client.engine.generateTraining('333.pll', 42);
const timeline = await client.engine.playerTimeline('sq1', '(1,0) /');
const frame = await client.engine.playerSvg('sq1', '(1,0) /', 1, 0.5, { yaw: 0.6, pitch: -0.2 });
client.dispose();
```

For direct synchronous calls, initialize `createCubegin` from `cubegin`; provide
WASM bytes or a module URL where automatic asset resolution is unavailable.
`playerSvg` accepts optional `{ yaw, pitch }` offsets in radians from the puzzle's default camera.
Omit the offsets to use the default view. The offsets affect the SVG projection only.

## Interactive rendering

`cubegin/render` renders a static puzzle position or a scramble animation in a
browser element with a set width and height. Use the same timeline and frame
source for both.

```ts
import { createPuzzlePlayer } from 'cubegin/render';
import { createWorkerClient } from 'cubegin/worker';

const host = document.querySelector<HTMLElement>('#puzzle')!;
const client = createWorkerClient();
const event = 'clock';
const algorithm = 'UR3+ y2 U2-';
const timeline = await client.engine.playerTimeline(event, algorithm);
const player = createPuzzlePlayer(host, { onError: console.error });
player.load(timeline, (step, progress) => client.engine.playerFrame(event, algorithm, step, progress));
await player.seek(timeline.steps.length); // Show the final state.
player.play(); // Replay the scramble from the start.

// When removing the view, call player.dispose() and client.dispose().
```

The player uses Three.js in the browser. Pass presentation overrides as the third
argument to `load`. Use `player.scene.present()` and `setFaceAppearance()` to edit
a live view. `createPuzzleFrames()` samples the same timeline for captures or
other consumers. The native bindings expose `playerTimeline`, `playerFrame`,
and `playerSvg` for use with a native renderer.

Schedule heavy searches on a Worker. `dispose` terminates pending Worker calls.

Run `cargo xtask verify-packages` from the repository root to build and verify the npm package. See the [workspace verification guide](../../docs/testing.md).
