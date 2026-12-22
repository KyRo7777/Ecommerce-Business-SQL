// Generates a Tableau workbook (.twb) with 4 worksheets and 1 dashboard from small CSV files.
const fs = require('fs');
const dir = process.argv[2];            // folder with the csv files
const out = process.argv[3];            // output .twb path
const esc = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/'/g, '&apos;');

const sources = {
  ms: { file: 'monthly_sales.csv', cols: [['month', 'date'], ['orders', 'integer'], ['revenue', 'real'], ['aov', 'real']] },
  tc: { file: 'top_categories.csv', cols: [['category', 'string'], ['revenue', 'real'], ['units', 'integer'], ['orders', 'integer']] },
  ds: { file: 'delivery_by_state.csv', cols: [['state', 'string'], ['delivered_orders', 'integer'], ['avg_days', 'real'], ['median_days', 'integer'], ['late_pct', 'real']] },
  rd: { file: 'review_by_delay.csv', cols: [['delay_bucket', 'string'], ['orders', 'integer'], ['avg_review', 'real'], ['pct_1_2_stars', 'real']] },
};
const dsName = k => 'federated.' + k + '0000000000000000000000000';
const role = t => (t === 'string' || t === 'date') ? 'dimension' : 'measure';
const typ = t => t === 'string' ? 'nominal' : t === 'date' ? 'ordinal' : 'quantitative';

function datasource(k) {
  const s = sources[k], name = s.file.replace('.csv', '');
  const cols = s.cols.map(([n, t], i) => `<column datatype='${t}' name='${n}' ordinal='${i}'/>`).join('');
  const cdefs = s.cols.map(([n, t]) => `<column datatype='${t}' name='[${n}]' role='${role(t)}' type='${typ(t)}'/>`).join('');
  return `<datasource caption='${name}' inline='true' name='${dsName(k)}' version='18.1'>
      <connection class='federated'>
        <named-connections>
          <named-connection caption='${name}' name='hyper.${k}'>
            <connection class='hyper' dbname='${esc(dir)}/${name}.hyper' default-settings='yes' schema='Extract' sslmode='' tablename='Extract' username='tableau_internal_user'/>
          </named-connection>
        </named-connections>
        <relation connection='hyper.${k}' name='Extract' table='[Extract].[Extract]' type='table'/>
      </connection>
      <aliases enabled='yes'/>
      ${cdefs}
      <extract count='-1' enabled='true' units='records'>
        <connection class='hyper' dbname='${esc(dir)}/${name}.hyper' schema='Extract' sslmode='' tablename='Extract' username='tableau_internal_user'>
          <relation name='Extract' table='[Extract].[Extract]' type='table'/>
        </connection>
      </extract>
    </datasource>`;
}

// worksheet builder: dims/measures used, instances, rows/cols, mark, label, sort
function sheet({ name, title, k, instances, rows, cols, mark, label, sort, fmt }) {
  const ds = dsName(k), s = sources[k];
  const used = new Set(instances.map(i => i.col));
  const cdefs = s.cols.filter(([n]) => used.has(n)).map(([n, t]) => `<column datatype='${t}' name='[${n}]' role='${role(t)}' type='${typ(t)}'/>`).join('');
  const inst = instances.map(i => `<column-instance column='[${i.col}]' derivation='${i.der}' name='[${i.name}]' pivot='key' type='${i.type}'/>`).join('');
  const lbl = label ? `<encodings><text column='[${ds}].[${label}]'/></encodings><style><style-rule element='mark'><format attr='mark-labels-show' value='true'/></style-rule><style-rule element='label'><format attr='text-format' field='[${ds}].[${label}]' value='${fmt}'/></style-rule></style>` : '';
  const srt = sort ? `<sort class='computed' column='[${ds}].[${sort.col}]' direction='${sort.dir}' using='[${ds}].[${sort.using}]'/>` : '';
  return `<worksheet name='${esc(name)}'>
    <layout-options><title><formatted-text><run bold='true' fontsize='12'>${esc(title)}</run></formatted-text></title></layout-options>
    <table>
      <view>
        <datasources><datasource caption='${s.file.replace('.csv', '')}' name='${ds}'/></datasources>
        <datasource-dependencies datasource='${ds}'>${cdefs}${inst}</datasource-dependencies>
        ${srt}
        <aggregation value='true'/>
      </view>
      <style/>
      <panes><pane selection-relaxation-option='selection-relaxation-allow'><view><breakdown value='auto'/></view><mark class='${mark}'/>${lbl}</pane></panes>
      <rows>[${ds}].[${rows}]</rows>
      <cols>[${ds}].[${cols}]</cols>
    </table>
  </worksheet>`;
}

const sheets = [
  sheet({ name: 'Revenue per month', title: 'Revenue per month (Jan 2017 - Aug 2018)', k: 'ms',
    instances: [{ col: 'month', der: 'Month-Trunc', name: 'tmn:month:qk', type: 'quantitative' }, { col: 'revenue', der: 'Sum', name: 'sum:revenue:qk', type: 'quantitative' }],
    rows: 'sum:revenue:qk', cols: 'tmn:month:qk', mark: 'Bar' }),
  sheet({ name: 'Top categories', title: 'Top 10 categories by revenue', k: 'tc',
    instances: [{ col: 'category', der: 'None', name: 'none:category:nk', type: 'nominal' }, { col: 'revenue', der: 'Sum', name: 'sum:revenue:qk', type: 'quantitative' }],
    rows: 'none:category:nk', cols: 'sum:revenue:qk', mark: 'Bar', label: 'sum:revenue:qk', fmt: '#,##0', sort: { col: 'none:category:nk', dir: 'DESC', using: 'sum:revenue:qk' } }),
  sheet({ name: 'Delivery by state', title: 'Average days to deliver, by customer state', k: 'ds',
    instances: [{ col: 'state', der: 'None', name: 'none:state:nk', type: 'nominal' }, { col: 'avg_days', der: 'Sum', name: 'sum:avg_days:qk', type: 'quantitative' }],
    rows: 'sum:avg_days:qk', cols: 'none:state:nk', mark: 'Bar', sort: { col: 'none:state:nk', dir: 'ASC', using: 'sum:avg_days:qk' } }),
  sheet({ name: 'Review by delay', title: 'Average review score by delivery vs estimate', k: 'rd',
    instances: [{ col: 'delay_bucket', der: 'None', name: 'none:delay_bucket:nk', type: 'nominal' }, { col: 'avg_review', der: 'Sum', name: 'sum:avg_review:qk', type: 'quantitative' }],
    rows: 'none:delay_bucket:nk', cols: 'sum:avg_review:qk', mark: 'Bar', label: 'sum:avg_review:qk', fmt: '0.00' }),
];

const zone = (id, name, x, y, w, h) => `<zone h='${h}' id='${id}' name='${esc(name)}' w='${w}' x='${x}' y='${y}'/>`;
const dashboard = `<dashboard name='Olist business dashboard'>
      <style/>
      <size sizing-mode='automatic'/>
      <zones>
        <zone h='100000' id='4' type-v2='layout-basic' w='100000' x='0' y='0'>
          <zone h='9000' id='5' type-v2='text' w='100000' x='0' y='0'><formatted-text><run bold='true' fontsize='20'>Olist e-commerce: revenue, categories, delivery and reviews</run><run fontsize='11'>${esc('\nPostgreSQL results: 99,441 orders, R$13.59 M revenue. Delivery average 12.1 days, 6.8% late; late orders average 2.27 stars against 4.29.')}</run></formatted-text></zone>
          ${zone(6, 'Revenue per month', 0, 9000, 50000, 45500)}
          ${zone(7, 'Top categories', 50000, 9000, 50000, 45500)}
          ${zone(8, 'Delivery by state', 0, 54500, 50000, 45500)}
          ${zone(9, 'Review by delay', 50000, 54500, 50000, 45500)}
        </zone>
      </zones>
    </dashboard>`;

const xml = `<?xml version='1.0' encoding='utf-8' ?>
<workbook source-build='2026.3.0 (20263.26.0101.0000)' source-platform='win' version='18.1' xmlns:user='http://www.tableausoftware.com/xml/user'>
  <preferences><preference name='ui.encoding.shelf.height' value='24'/><preference name='ui.shelf.height' value='26'/></preferences>
  <datasources>
    ${Object.keys(sources).map(datasource).join('\n    ')}
  </datasources>
  <worksheets>
    ${sheets.join('\n    ')}
  </worksheets>
  <dashboards>
    ${dashboard}
  </dashboards>
  <windows source-height='30'>
    ${['Revenue per month', 'Top categories', 'Delivery by state', 'Review by delay'].map(n => `<window class='worksheet' name='${n}'><cards><edge name='left'><strip size='160'><card type='pages'/><card type='filters'/><card type='marks'/></strip></edge><edge name='top'><strip size='2147483647'><card type='columns'/></strip><strip size='2147483647'><card type='rows'/></strip><strip size='31'><card type='title'/></strip></edge></cards></window>`).join('\n    ')}
    <window class='dashboard' maximized='true' name='Olist business dashboard'><viewpoints/><active id='-1'/></window>
  </windows>
</workbook>
`;
fs.writeFileSync(out, xml);
console.log('wrote', out, xml.length);
