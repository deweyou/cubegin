const eventLabels: Record<string, [string, string]> = {
  '222': ['二阶', '2×2×2'], '333': ['三阶', '3×3×3'], '444': ['四阶', '4×4×4'],
  '555': ['五阶', '5×5×5'], '666': ['六阶', '6×6×6'], '777': ['七阶', '7×7×7'],
  '333bld': ['三阶盲拧', '3×3×3 Blindfolded'], '333fm': ['三阶最少步', '3×3×3 Fewest Moves'],
  '333oh': ['三阶单手', '3×3×3 One-Handed'], '444bld': ['四阶盲拧', '4×4×4 Blindfolded'],
  '555bld': ['五阶盲拧', '5×5×5 Blindfolded'], '333mbld': ['三阶多盲', '3×3×3 Multi-Blind'],
  clock: ['魔表', 'Clock'], minx: ['五魔方', 'Megaminx'], pyram: ['金字塔', 'Pyraminx'], skewb: ['斜转', 'Skewb'],
}

const exampleAlgorithms: Record<string, string> = {
  pyram: "R U l b'", skewb: 'R U B', minx: 'R++ D-- U',
  sq1: '(1,0) / (0,3) /', clock: 'UR3+ y2 U2-', fto: 'U R BL BR',
}

export function eventLabel(event: string, english: boolean) {
  return eventLabels[event]?.[english ? 1 : 0] ?? { sq1: 'Square-1', fto: 'FTO' }[event] ?? event
}

export function exampleAlgorithm(event: string) {
  return exampleAlgorithms[event] ?? "R U R' U'"
}

export function integerInRange(value: string | number, min: number, max: number) {
  const number = Number(value)
  if (value === '' || !Number.isInteger(number) || number < min || number > max) throw new RangeError(`${min}–${max}`)
  return number
}
