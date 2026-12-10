import { Matrix4, Vector3 } from 'three'

export interface PuzzleFace {
  id: string
  normal: Vector3
  color: string
}

export type StickerVisibility = 'visible' | 'dimmed' | 'hidden'

export interface FaceAppearance {
  color: string
  visibility: StickerVisibility
}

export const dimmedStickerColor = '#6b7280'

export interface PuzzleOrientation {
  top: string
  front: string
  sourceByFace: Record<string, string>
}

const faceOrder = ['U', 'F', 'R', 'BR', 'BL', 'L', 'D', 'B', 'DBL', 'DL', 'DR', 'DBR']

function basis(top: Vector3, front: Vector3) {
  const right = new Vector3().crossVectors(top, front).normalize()
  return new Matrix4().makeBasis(right, top, new Vector3().crossVectors(right, top))
}

export function puzzleAppearance(event: string, faces: readonly PuzzleFace[]) {
  const sorted = [...faces].sort((left, right) => faceOrder.indexOf(left.id) - faceOrder.indexOf(right.id))
  const referenceTop = sorted.find(face => face.id === (event === 'pyram' ? 'D' : 'U'))
  const referenceFront = sorted.find(face => face.id === 'F')
  const orientations: PuzzleOrientation[] = []
  if (!referenceTop || !referenceFront) return { faces: sorted, orientations }

  const reference = basis(referenceTop.normal, referenceFront.normal).transpose()
  const alignment = referenceTop.normal.dot(referenceFront.normal)
  const topCandidates = event === 'sq1' ? sorted.filter(face => face.id === 'U' || face.id === 'D') : sorted
  const projected = new Vector3()
  for (const top of topCandidates) {
    for (const front of sorted) {
      if (Math.abs(top.normal.dot(front.normal) - alignment) > 0.001) continue
      const rotation = basis(top.normal, front.normal).multiply(reference)
      const sourceByFace: Record<string, string> = {}
      for (const target of sorted) {
        projected.copy(target.normal).applyMatrix4(rotation)
        const source = sorted.find(face => face.normal.dot(projected) > 0.999)
        if (source) sourceByFace[target.id] = source.id
      }
      if (new Set(Object.values(sourceByFace)).size === sorted.length) {
        orientations.push({ top: top.id, front: front.id, sourceByFace })
      }
    }
  }

  return {
    faces: sorted, orientations,
    defaultOrientation: orientations.find(orientation => orientation.top === referenceTop.id && orientation.front === referenceFront.id),
  }
}
