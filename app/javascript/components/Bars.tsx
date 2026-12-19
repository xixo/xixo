import { useState } from 'react'
import type { Chart } from '../measures'

const HEIGHT = 72
const LEAST = 2

export function Bars({ chart }: { chart: Chart }) {
  const [over, setOver] = useState<number | null>(null)
  const most = Math.max(...chart.bars.map((bar) => bar.value ?? 0), 0)
  const shown = over === null ? null : chart.bars[over]

  return (
    <figure className="chart">
      <figcaption>
        <span className="chart-title">{chart.title}</span>
        <span className="chart-total figure">{shown?.told ?? chart.total}</span>
        <span className="chart-note">{shown?.when ?? chart.note}</span>
      </figcaption>

      <div
        className="chart-bars"
        aria-hidden
        style={{ height: HEIGHT }}
        onPointerLeave={() => setOver(null)}
      >
        {chart.bars.map((bar, index) => (
          <span
            key={bar.at}
            className="chart-slot"
            data-over={over === index}
            onPointerEnter={() => setOver(index)}
          >
            {bar.value !== null && (
              <span
                className="chart-bar"
                data-none={bar.value === 0}
                style={{
                  height:
                    bar.value === 0
                      ? LEAST
                      : Math.max((bar.value / most) * HEIGHT, LEAST * 2),
                }}
              />
            )}
          </span>
        ))}
      </div>
      <div className="chart-ends" aria-hidden>
        <span>{chart.bars[0]?.when}</span>
        <span>Now</span>
      </div>

      <details className="problem-more">
        <summary>
          Numbers<span className="offscreen"> for {chart.title}</span>
        </summary>
        <table>
          <tbody>
            {chart.bars
              .filter((bar) => bar.value !== null)
              .map((bar) => (
                <tr key={bar.at}>
                  <th scope="row">{bar.when}</th>
                  <td>{bar.told}</td>
                </tr>
              ))}
          </tbody>
        </table>
      </details>
    </figure>
  )
}
