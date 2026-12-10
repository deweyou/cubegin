export type PuzzleView = 'perspective' | 'top' | 'diagram' | 'corner' | 'edge' | 'face'
export type CameraMode = 'fixed' | 'free' | 'spin'

export interface CameraOrbit {
  /** Azimuth and elevation in degrees. */
  yaw: number
  pitch: number
  up?: readonly [number, number, number]
}

interface OrientationReferences {
  top: string
  front: string
}

export interface RenderPuzzle {
  id: string
  views: readonly [PuzzleView, PuzzleView]
  distances: Record<string, number>
  maxDistance?: number
  topFromApex?: boolean
  canShowLowerLayers?: boolean
  foldWidth?: number
  hiddenFaceRing?: boolean
  squareOneStyle?: boolean
  roundedStickers?: boolean
  clockStyle?: boolean
  cameraOrbits: Partial<Record<PuzzleView, CameraOrbit>>
  orientationReferences?: Partial<Record<PuzzleView, OrientationReferences>>
}

const cubeViews = ['perspective', 'top'] as const
const cubeOrbit = { perspective: { yaw: 30, pitch: 25 } }
function cube(id: string, left: number, down: number, back: number): RenderPuzzle {
  return { id, views: cubeViews, distances: { L: left, D: down, B: back }, cameraOrbits: cubeOrbit, canShowLowerLayers: id === '333' }
}

export const renderPuzzles: RenderPuzzle[] = [
  cube('222', 16, 16, 23),
  cube('333', 16, 16, 21),
  cube('444', 16, 17, 23),
  cube('555', 17, 18, 22),
  cube('666', 17, 18, 22),
  cube('777', 17, 18, 22),
  {
    id: 'fto', views: ['corner', 'edge'], distances: { all: 18 },
    cameraOrbits: {
      corner: { yaw: 0, pitch: 90, up: [-1, 0, 1] },
      edge: { yaw: -45, pitch: 35.2644, up: [-1, 1, -2] },
    },
    orientationReferences: { edge: { top: 'R', front: 'F' } },
  },
  {
    id: 'sq1', views: cubeViews, distances: { L: 44, D: 42, B: 65 }, maxDistance: 75,
    foldWidth: 0.66, squareOneStyle: true, cameraOrbits: cubeOrbit,
  },
  {
    id: 'minx', views: cubeViews, distances: { BL: 19, BR: 16, DBL: 21, DBR: 15, D: 18 },
    foldWidth: 0.61, hiddenFaceRing: true, roundedStickers: true,
    cameraOrbits: { perspective: { yaw: 165, pitch: -26, up: [0, -1, 0] } },
    orientationReferences: { perspective: { top: 'D', front: 'DBL' } },
  },
  {
    id: 'pyram', views: cubeViews, distances: { L: 23, R: 23, D: 13 },
    topFromApex: true, roundedStickers: true, cameraOrbits: { perspective: { yaw: 47, pitch: 16 } },
  },
  {
    id: 'clock', views: ['perspective', 'face'], distances: {}, clockStyle: true,
    cameraOrbits: { perspective: { yaw: 24, pitch: 15 }, face: { yaw: 0, pitch: 0 } },
  },
  {
    id: 'skewb', views: ['perspective', 'diagram'], distances: { L: 18, B: 18, D: 15 },
    roundedStickers: true, cameraOrbits: { perspective: { yaw: 45, pitch: 27 } },
  },
]

export const isDiagramView = (view: PuzzleView) => view === 'top' || view === 'diagram' || view === 'face'
