// Writes a Tableau workbook (.twb): 4 worksheets and 1 dashboard on top of four small extracts (.hyper).
// usage: node build_workbook.js <folder with the .hyper files> <output .twb>
const fs = require('fs');
const dir = process.argv[2];
const out = process.argv[3];
const esc = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/'/g, '&apos;');

const BLUE = '#2b6cb0', ORANGE = '#e8833a', RED = '#c53030';

// field = [name, datatype, caption shown on axes and headers]
const sources = {
  ms: { file: 'monthly_sales', cols: [['month', 'date', 'Purchase month'], ['orders', 'integer', 'Orders'], ['revenue', 'real', 'Revenue (R$)'], ['aov', 'real', 'Average order value (R$)']] },
  tc: { file: 'top_categories', cols: [['category', 'string', 'Category'], ['revenue', 'real', 'Revenue (R$)'], ['units', 'integer', 'Units sold'], ['orders', 'integer', 'Orders'], ['highlight', 'string', 'Highlight']] },
  ds: { file: 'delivery_by_state', cols: [['state', 'string', 'State'], ['delivered_orders', 'integer', 'Delivered orders'], ['avg_days', 'real', 'Average days to deliver'], ['median_days', 'integer', 'Median days to deliver'], ['late_pct', 'real', 'Late deliveries (%)'], ['region', 'string', 'Region group']] },
  rd: { file: 'review_by_delay', cols: [['delay_bucket', 'string', 'Delivery vs estimate', { '1 a week or more early': '7+ days early', '2 on time (0-6 days early)': 'On time (0-6 days early)', '3 1-3 days late': '1-3 days late', '4 4-7 days late': '4-7 days late', '5 more than 7 days late': '8+ days late' }], ['orders', 'integer', 'Orders'], ['avg_review', 'real', 'Average review score (1-5)'], ['pct_1_2_stars', 'real', '1-2 star reviews (%)'], ['status', 'string', 'Delivery status']] },
};
const dsName = k => 'federated.' + k + '0000000000000000000000000';
const role = t => (t === 'string' || t === 'date') ? 'dimension' : 'measure';
const typ = t => t === 'string' ? 'nominal' : t === 'date' ? 'ordinal' : 'quantitative';
const coldef = ([n, t, c, al]) => al
  ? `<column caption='${esc(c)}' datatype='${t}' name='[${n}]' role='${role(t)}' type='${typ(t)}'><aliases>${Object.entries(al).map(([k, v]) => `<alias key='&quot;${esc(k)}&quot;' value='${esc(v)}'/>`).join('')}</aliases></column>`
  : `<column caption='${esc(c)}' datatype='${t}' name='[${n}]' role='${role(t)}' type='${typ(t)}'/>`;

function datasource(k) {
  const s = sources[k];
  const hy = `${esc(dir)}/${s.file}.hyper`;
  return `<datasource caption='${s.file}' inline='true' name='${dsName(k)}' version='18.1'>
      <connection class='federated'>
        <named-connections>
          <named-connection caption='${s.file}' name='hyper.${k}'>
            <connection class='hyper' dbname='${hy}' default-settings='yes' schema='Extract' sslmode='' tablename='Extract' username='tableau_internal_user'/>
          </named-connection>
        </named-connections>
        <relation connection='hyper.${k}' name='Extract' table='[Extract].[Extract]' type='table'/>
      </connection>
      <aliases enabled='yes'/>
      ${s.cols.map(coldef).join('\n      ')}
      <extract count='-1' enabled='true' units='records'>
        <connection class='hyper' dbname='${hy}' schema='Extract' sslmode='' tablename='Extract' username='tableau_internal_user'>
          <relation name='Extract' table='[Extract].[Extract]' type='table'/>
        </connection>
      </extract>
    </datasource>`;
}

// palette: field instance -> {bucket value: colour}
const palette = (ds, field, map) => `<encoding attr='color' field='[${ds}].[${field}]' type='palette'>${Object.entries(map).map(([v, c]) => `<map to='${c}'><bucket>&quot;${esc(v)}&quot;</bucket></map>`).join('')}</encoding>`;

function sheet(o) {
  const ds = dsName(o.k), s = sources[o.k];
  const used = new Set(o.instances.map(i => i.col));
  const cdefs = s.cols.filter(([n]) => used.has(n)).map(coldef).join('');
  const inst = o.instances.map(i => `<column-instance column='[${i.col}]' derivation='${i.der}' name='[${i.name}]' pivot='key' type='${i.type}'/>`).join('');
  const f = n => `[${ds}].[${n}]`;
  const srt = o.sort ? `<sort class='computed' column='${f(o.sort.col)}' direction='${o.sort.dir}' using='${f(o.sort.using)}'/>` : '';
  // sheet-wide style: axis formats and titles
  const axisRules = (o.axis || []).map(a => `<format attr='${a.attr}' ${a.attr === 'title' ? "class='0' " : ''}field='${f(a.field)}' scope='${a.scope}' value='${esc(a.value)}'/>`).join('');
  // pane: mark colour / palette / labels
  let enc = '', rules = '', tableRules = '';
  if (o.colorBy) { enc += `<color column='${f(o.colorBy.field)}'/>`; if (o.colorBy.map) tableRules += `<style-rule element='mark'>${palette(ds, o.colorBy.field, o.colorBy.map)}</style-rule>`; }
  else rules += `<format attr='mark-color' value='${BLUE}'/>`;
  if (o.label) { enc += `<text column='${f(o.label.field)}'/>`; rules += `<format attr='mark-labels-show' value='true'/>`; tableRules += `<style-rule element='label'><format attr='text-format' field='${f(o.label.field)}' value='${esc(o.label.fmt)}'/></style-rule>`; }
  if (o.headerWidth) tableRules += `<style-rule element='header'><format attr='width' field='${f(o.headerWidth.field)}' value='${o.headerWidth.value}'/></style-rule>`;
  const sheetStyle = (axisRules || tableRules) ? `<style>${axisRules ? `<style-rule element='axis'>${axisRules}</style-rule>` : ''}${tableRules}</style>` : '<style/>';
  const paneStyle = rules ? `<style><style-rule element='mark'>${rules}</style-rule></style>` : '';
  return `<worksheet name='${esc(o.name)}'>
    <layout-options><title><formatted-text><run bold='true' fontcolor='#1a202c' fontsize='12'>${esc(o.title)}</run></formatted-text></title></layout-options>
    <table>
      <view>
        <datasources><datasource caption='${s.file}' name='${ds}'/></datasources>
        <datasource-dependencies datasource='${ds}'>${cdefs}${inst}</datasource-dependencies>
        ${srt}
        <aggregation value='true'/>
      </view>
      ${sheetStyle}
      <panes><pane selection-relaxation-option='selection-relaxation-allow'><view><breakdown value='auto'/></view><mark class='${o.mark}'/>${enc ? `<encodings>${enc}</encodings>` : ''}${paneStyle}</pane></panes>
      <rows>${f(o.rows)}</rows>
      <cols>${f(o.cols)}</cols>
    </table>
  </worksheet>`;
}

const north = ['AC', 'AM', 'AP', 'PA', 'RO', 'RR', 'TO'];
const states = ['SP', 'PR', 'MG', 'DF', 'SC', 'RS', 'RJ', 'GO', 'MS', 'ES', 'TO', 'MT', 'PE', 'RN', 'BA', 'RO', 'PI', 'PB', 'AC', 'CE', 'SE', 'MA', 'PA', 'AL', 'AM', 'AP', 'RR'];
const cats = ['health_beauty', 'watches_gifts', 'bed_bath_table', 'sports_leisure', 'computers_accessories', 'furniture_decor', 'cool_stuff', 'housewares', 'auto', 'garden_tools'];
const buckets = ['1 a week or more early', '2 on time (0-6 days early)', '3 1-3 days late', '4 4-7 days late', '5 more than 7 days late'];

const sheets = [
  sheet({ name: 'Revenue per month', title: 'Revenue per month, Jan 2017 to Aug 2018 (R$)', k: 'ms', mark: 'Bar',
    instances: [{ col: 'month', der: 'Month-Trunc', name: 'tmn:month:qk', type: 'quantitative' }, { col: 'revenue', der: 'Sum', name: 'sum:revenue:qk', type: 'quantitative' }],
    rows: 'sum:revenue:qk', cols: 'tmn:month:qk',
    axis: [{ attr: 'title', field: 'tmn:month:qk', scope: 'cols', value: 'Purchase month' }, { attr: 'text-format', field: 'tmn:month:qk', scope: 'cols', value: 'mmm yyyy' },
           { attr: 'text-format', field: 'sum:revenue:qk', scope: 'rows', value: 'n#,##0' }] }),
  sheet({ name: 'Top categories', title: 'Top 10 categories by revenue (top 3 in orange)', k: 'tc', mark: 'Bar',
    instances: [{ col: 'highlight', der: 'None', name: 'none:highlight:nk', type: 'nominal' }, { col: 'category', der: 'None', name: 'none:category:nk', type: 'nominal' }, { col: 'revenue', der: 'Sum', name: 'sum:revenue:qk', type: 'quantitative' }],
    rows: 'none:category:nk', cols: 'sum:revenue:qk', sort: { col: 'none:category:nk', dir: 'DESC', using: 'sum:revenue:qk' },
    label: { field: 'sum:revenue:qk', fmt: 'n#,##0' }, headerWidth: { field: 'none:category:nk', value: 150 },
    axis: [{ attr: 'text-format', field: 'sum:revenue:qk', scope: 'cols', value: 'n#,##0' }],
    colorBy: { field: 'none:highlight:nk' } }),
  sheet({ name: 'Delivery by state', title: 'Days to deliver by state (blue South/South-East, orange Centre-West/North-East, red North)', k: 'ds', mark: 'Bar',
    instances: [{ col: 'region', der: 'None', name: 'none:region:nk', type: 'nominal' }, { col: 'state', der: 'None', name: 'none:state:nk', type: 'nominal' }, { col: 'avg_days', der: 'Sum', name: 'sum:avg_days:qk', type: 'quantitative' }],
    rows: 'none:state:nk', cols: 'sum:avg_days:qk', sort: { col: 'none:state:nk', dir: 'DESC', using: 'sum:avg_days:qk' },
    label: { field: 'sum:avg_days:qk', fmt: 'n0.0' }, headerWidth: { field: 'none:state:nk', value: 80 },
    axis: [{ attr: 'text-format', field: 'sum:avg_days:qk', scope: 'cols', value: 'n0' }],
    colorBy: { field: 'none:region:nk' } }),
  sheet({ name: 'Review by delay', title: 'Average review score by delivery against the estimate (red = 4 or more days late)', k: 'rd', mark: 'Bar',
    instances: [{ col: 'status', der: 'None', name: 'none:status:nk', type: 'nominal' }, { col: 'delay_bucket', der: 'None', name: 'none:delay_bucket:nk', type: 'nominal' }, { col: 'avg_review', der: 'Sum', name: 'sum:avg_review:qk', type: 'quantitative' }],
    rows: 'none:delay_bucket:nk', cols: 'sum:avg_review:qk', sort: { col: 'none:delay_bucket:nk', dir: 'DESC', using: 'sum:avg_review:qk' },
    label: { field: 'sum:avg_review:qk', fmt: 'n0.00' }, headerWidth: { field: 'none:delay_bucket:nk', value: 150 },
    axis: [{ attr: 'text-format', field: 'sum:avg_review:qk', scope: 'cols', value: 'n0' }],
    colorBy: { field: 'none:status:nk' } }),
];

const zone = (id, name, x, y, w, h) => `<zone h='${h}' id='${id}' name='${esc(name)}' w='${w}' x='${x}' y='${y}'/>`;
const textZone = (id, x, y, w, h, runs) => `<zone h='${h}' id='${id}' type-v2='text' w='${w}' x='${x}' y='${y}'><formatted-text>${runs}</formatted-text></zone>`;
const dashboard = `<dashboard name='Olist business dashboard'>
      <style/>
      <size sizing-mode='automatic'/>
      <zones>
        <zone h='100000' id='4' type-v2='layout-basic' w='100000' x='0' y='0'>
          ${textZone(5, 0, 0, 100000, 9500, `<run bold='true' fontcolor='#1a202c' fontsize='20'>Olist e-commerce: revenue, categories, delivery and reviews</run><run fontcolor='#4a5568' fontsize='11'>${esc('\n99,441 orders and R$13.59 M revenue. Average delivery 12.1 days, 6.8% late. Late orders score 2.27 stars on average, on-time orders 4.29.')}</run>`)}
          ${zone(6, 'Revenue per month', 0, 9500, 50000, 21000)}
          ${zone(7, 'Top categories', 50000, 9500, 50000, 48000)}
          ${zone(8, 'Delivery by state', 0, 30500, 50000, 65000)}
          ${zone(9, 'Review by delay', 50000, 57500, 50000, 38000)}
          ${textZone(10, 0, 95500, 100000, 4500, `<run fontcolor='#718096' fontsize='9'>${esc('Source: SQL results of the Ecommerce-Business-SQL project (PostgreSQL), Olist Brazilian E-Commerce Public Dataset, CC BY-NC-SA 4.0.')}</run>`)}
        </zone>
      </zones>
    </dashboard>`;

const names = sheets.map(s => /<worksheet name='([^']*)'/.exec(s)[1]);
const xml = `<?xml version='1.0' encoding='utf-8' ?>
<workbook source-build='2026.3.3 (20263.26.1214.1327)' source-platform='win' version='18.1' xmlns:user='http://www.tableausoftware.com/xml/user'>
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
    ${names.map(n => `<window class='worksheet' name='${n}'><cards><edge name='left'><strip size='160'><card type='pages'/><card type='filters'/><card type='marks'/></strip></edge><edge name='top'><strip size='2147483647'><card type='columns'/></strip><strip size='2147483647'><card type='rows'/></strip><strip size='31'><card type='title'/></strip></edge></cards><viewpoint><zoom type='entire-view'/></viewpoint></window>`).join('\n    ')}
    <window class='dashboard' maximized='true' name='Olist business dashboard'><viewpoints/><active id='-1'/></window>
  </windows>
</workbook>
`;
fs.writeFileSync(out, xml);
console.log('wrote', out, xml.length);

