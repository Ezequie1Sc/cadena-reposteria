import { Component, input } from '@angular/core';

@Component({
  selector: 'dg-data-table',
  template: `
    <div
      class="list-table"
      tabindex="0"
      role="region"
      [attr.aria-label]="caption()"
    >
      <table role="table">
        <caption class="list-caption">
          {{
            caption()
          }}
        </caption>
        <thead role="rowgroup">
          <tr role="row">
            @for (column of headers(); track $index) {
              <th role="columnheader" scope="col" [class.list-end]="numeric().includes($index)">
                {{ column }}
              </th>
            }
          </tr>
        </thead>
        <tbody role="rowgroup">
          @for (row of rows(); track $index) {
            <tr role="row">
              @for (cell of row; track $index) {
                <td
                  role="cell"
                  [attr.data-label]="headers()[$index]"
                  [class.list-end]="numeric().includes($index)"
                >
                  {{ cell }}
                </td>
              }
            </tr>
          }
        </tbody>
      </table>
    </div>
  `,
})
export class DataTable {
  readonly caption = input.required<string>();
  readonly headers = input.required<readonly string[]>();
  /** Índices de las columnas con importes o cantidades. */
  readonly numeric = input<readonly number[]>([]);
  readonly rows = input.required<readonly (readonly string[])[]>();
}
