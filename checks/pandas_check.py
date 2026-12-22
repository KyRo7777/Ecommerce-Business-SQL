"""Independent pandas check of every number in the SQL results.
Reads only the files in data/ (never the database), recomputes each value with pandas/scipy and compares it with the
CSVs that the SQL files wrote to results/. Run from the repo root after sql/03_tests.sql and sql/04_analysis.sql:
    python3 checks/pandas_check.py
Writes checks/results/pandas_vs_sql.csv (one row per compared item) and checks/results/stat_tests.txt."""
import numpy as np, pandas as pd
from scipy import stats

D, R = 'data/', 'results/'
o = pd.read_csv(D + 'olist_orders_dataset.csv', parse_dates=['order_purchase_timestamp', 'order_approved_at', 'order_delivered_carrier_date',
                                                           'order_delivered_customer_date', 'order_estimated_delivery_date'])
c = pd.read_csv(D + 'olist_customers_dataset.csv')
i = pd.read_csv(D + 'olist_order_items_dataset.csv')
p = pd.read_csv(D + 'olist_order_payments_dataset.csv')
r = pd.read_csv(D + 'olist_order_reviews_dataset.csv', parse_dates=['review_answer_timestamp'])
pr = pd.read_csv(D + 'olist_products_dataset.csv')
tr = pd.read_csv(D + 'product_category_name_translation.csv', encoding='utf-8-sig')
g = pd.read_csv(D + 'olist_geolocation_dataset.csv.gz')
sl = pd.read_csv(D + 'olist_sellers_dataset.csv')

ia = i.groupby('order_id').agg(n_items=('order_item_id', 'size'), revenue=('price', 'sum'), freight=('freight_value', 'sum'))
pa = p.groupby('order_id').agg(paid=('payment_value', 'sum'), ntypes=('payment_type', 'nunique'), maxinst=('payment_installments', 'max'))
rl = (r.sort_values(['order_id', 'review_answer_timestamp', 'review_id'], ascending=[True, False, True])
        .drop_duplicates('order_id').set_index('order_id')[['review_score']])
S = (o.merge(c[['customer_id', 'customer_unique_id', 'customer_state']], on='customer_id').set_index('order_id')
       .join(ia).join(pa).join(rl))
for col in ('n_items', 'revenue', 'freight'):
    S[col] = S[col].fillna(0)
S['order_total'] = S.revenue + S.freight
S['deliv'] = (S.order_status == 'delivered') & S.order_delivered_customer_date.notna()
dt = S.order_delivered_customer_date - S.order_purchase_timestamp
S['days'] = np.where(S.deliv, np.floor(dt.dt.total_seconds() / 86400), np.nan)
S['late'] = np.where(S.deliv, (S.order_delivered_customer_date.dt.normalize() > S.order_estimated_delivery_date.dt.normalize()).astype(float), np.nan)
S['month'] = S.order_purchase_timestamp.dt.to_period('M').dt.to_timestamp()
DV = S[S.deliv]
DR = DV[DV.review_score.notna()]
mon = S.groupby('month').agg(orders=('revenue', 'size'), rev=('revenue', 'sum'))
catname = (i.merge(pr[['product_id', 'product_category_name']], on='product_id').merge(tr, on='product_category_name', how='left'))
catname['category'] = catname.product_category_name_english.fillna(catname.product_category_name).fillna('unknown')
catrev = catname.groupby('category').price.sum().sort_values(ascending=False)
strev = S.groupby('customer_state').revenue.sum()
cu = S.groupby('customer_unique_id').size()
pay_share = p.payment_type.value_counts(normalize=True) * 100
dstate = DV.groupby('customer_state').days.mean()
sell = i.groupby('seller_id').price.sum().sort_values(ascending=False)
x = S[(S.n_items > 0) & (S.order_total > 0) & S.review_score.notna()]
fs = x.freight / x.order_total
rho = stats.spearmanr(fs, x.review_score)[0]
late_r, ok_r = DR[DR.late == 1].review_score, DR[DR.late == 0].review_score
welch = stats.ttest_ind(late_r, ok_r, equal_var=False)
anova = stats.f_oneway(*[g_.days.values for _, g_ in DV.groupby('customer_state')])
bf = mon.loc['2017-11-01', 'rev'] / mon.loc['2017-01-01':'2017-10-01', 'rev'].mean()

px = {
 'A1': (S.n_items == 0).sum(), 'A2': (~i.order_id.isin(o.order_id)).sum(),
 'A3': (((S.n_items > 0) & S.paid.notna()) & ((S.paid - S.order_total).abs() > 1)).sum(), 'A3b': ((S.n_items > 0) & S.paid.notna()).sum(),
 'A4': c.customer_unique_id.nunique(), 'A5': len(S), 'A6': S.revenue.sum() / 1e6, 'A6b': S.revenue.sum() - i.price.sum(),
 'T1': len(o), 'T2': len(i), 'T3': len(p), 'T4': len(r), 'T5': len(c), 'T6': len(pr), 'T7': len(sl), 'T8': len(g),
 'D1': pr.product_category_name.isna().sum(),
 'D1b': pr.merge(tr, on='product_category_name', how='left').product_category_name_english.isna().sum(),
 'D2': len(g) - len(g.drop_duplicates()), 'D3': 100 * o.order_delivered_customer_date.isna().mean(), 'D4': 100 * r.review_comment_title.isna().mean(),
 'S1': late_r.mean(), 'S2': ok_r.mean(), 'S3': rho, 'S4': dstate['SP'], 'S5': dstate['RR'], 'S6': welch.statistic, 'S7': anova.statistic,
 'O1': i.price.sum() / 1e6, 'O2': i.freight_value.sum() / 1e6, 'O3': len(o), 'O4': S.revenue.sum() / len(S), 'O4b': S.revenue.sum() / (S.n_items > 0).sum(),
 'O5': S[S.n_items > 0].revenue.median(), 'O6': mon.loc['2017-01-01', 'orders'], 'O7': mon.loc['2018-01-01':'2018-08-01', 'orders'].mean(),
 'O8': mon.loc['2018-01-01':'2018-08-01', 'rev'].sum() / mon.loc['2017-01-01':'2017-08-01', 'rev'].sum(),
 'O9': int(mon.orders.idxmax().strftime('%Y%m')), 'O9b': mon.orders.max(),
 'O10a': catrev.iloc[:3].min() / 1e6, 'O10b': catrev.iloc[:3].max() / 1e6,
 'O10c': len(set(catrev.index[:3]) & {'health_beauty', 'watches_gifts', 'bed_bath_table'}),
 'O11': 100 * strev['SP'] / strev.sum(), 'O12': 100 * strev[['SP', 'RJ', 'MG']].sum() / strev.sum(), 'O13': 100 * (cu > 1).mean(),
 'O14a': pay_share['credit_card'], 'O14b': p[p.payment_type == 'credit_card'].payment_installments.mean(),
 'O14c': pay_share['boleto'], 'O14d': pay_share['voucher'], 'O14e': pay_share['debit_card'],
 'O15a': DV.days.mean(), 'O15b': 100 * DV.late.mean(), 'O16a': dstate['SP'],
 'O16b': int(dstate[['AM', 'AP', 'RR']].between(25.95, 29.05).sum()),
 'O16c': int(dstate[['AC', 'AM', 'AP', 'PA', 'RO', 'RR', 'TO']].between(25.95, 29.05).sum()),
 'O17a': r.review_score.mean(), 'O17b': rl.review_score.mean(), 'O17c': 100 * (r.review_score == 5).mean(), 'O17d': 100 * (r.review_score == 1).mean(),
 'O18': 100 * (DR[DR.late == 1].review_score <= 2).mean(), 'O19': 100 * sell.iloc[:int(np.floor(0.1 * len(sell)))].sum() / sell.sum(),
 'O20': 100 * o.order_status.isin(['canceled', 'unavailable']).mean(), 'R1': 100 * (cu == 1).mean(),
 'R2': 100 * (DR[DR.review_score == 1].late == 1).mean(), 'R3': bf,
}

rows = []
gc = pd.read_csv(R + 'guide_checks.csv', dtype={'live_value': str})
for _, row in gc.iterrows():
    sql = row.live_value
    dec = len(sql.split('.')[1]) if '.' in sql else 0
    v = float(px[row.id])
    rows.append(dict(item='guide_check ' + row.id, sql=float(sql), pandas=round(v, dec), diff=abs(round(v, dec) - float(sql)), equal=abs(round(v, dec) - float(sql)) < 1e-9))

def cmp(name, a, b, keys, cols, tol=0.0051):
    """compare two frames on keys; every column in cols; tol is half a unit of the SQL rounding."""
    m = a.merge(b, on=keys, how='outer', suffixes=('_sql', '_pd'), indicator=True)
    missing = int((m['_merge'] != 'both').sum())
    worst, n = 0.0, 0
    for col in cols:
        d = (m[col + '_sql'].astype(float) - m[col + '_pd'].astype(float)).abs().fillna(0)
        worst = max(worst, float(d.max()))
        n += int(m[col + '_sql'].notna().sum())
    rows.append(dict(item=name, sql=n, pandas=len(m) - missing, diff=worst, equal=(missing == 0 and worst <= tol)))

def rd(f):
    import glob
    return pd.read_csv(glob.glob(R + f + '*.csv')[0])

# Q01
t = S.groupby('month').agg(orders=('revenue', 'size'), revenue=('revenue', 'sum'), owi=('n_items', lambda s: (s > 0).sum())).reset_index()
t['aov'] = t.revenue / t.owi
t['revenue_mom_pct'] = 100 * (t.revenue / t.revenue.shift() - 1)
t['orders_mom_pct'] = 100 * (t.orders / t.orders.shift() - 1)
q = rd('q01'); q['month'] = pd.to_datetime(q.month)
cmp('q01 monthly sales', q, t, ['month'], ['orders', 'revenue', 'aov', 'revenue_mom_pct', 'orders_mom_pct'], 0.051)
# Q02
t = catname.groupby('category').agg(revenue=('price', 'sum'), units=('price', 'size'), orders=('order_id', 'nunique')).reset_index()
t['revenue_rank'] = t.revenue.rank(method='min', ascending=False); t['units_rank'] = t.units.rank(method='min', ascending=False)
t = t[(t.revenue_rank <= 10) | (t.units_rank <= 10)]
q = rd('q02'); cmp('q02 top categories', q, t, ['category'], ['revenue', 'units', 'orders', 'revenue_rank', 'units_rank'])
# Q03a
t = S.groupby('customer_state').agg(orders=('revenue', 'size'), revenue=('revenue', 'sum')).reset_index().rename(columns={'customer_state': 'state'})
t['revenue_share_pct'] = 100 * t.revenue / t.revenue.sum()
t = t.sort_values('revenue', ascending=False); t['cumulative_share_pct'] = t.revenue_share_pct.cumsum()
cmp('q03a revenue by state', rd('q03a'), t, ['state'], ['orders', 'revenue', 'revenue_share_pct', 'cumulative_share_pct'])
# Q03b
f = i.merge(sl, on='seller_id').merge(o[['order_id', 'customer_id']], on='order_id').merge(c[['customer_id', 'customer_state']], on='customer_id')
t = f.groupby(['seller_state', 'customer_state']).agg(items=('price', 'size'), revenue=('price', 'sum')).reset_index()
t['share_pct'] = 100 * t.revenue / t.revenue.sum()
cmp('q03b state flow', rd('q03b'), t, ['seller_state', 'customer_state'], ['items', 'revenue', 'share_pct'], 0.00051)
# Q04
d = S.groupby(S.order_purchase_timestamp.dt.normalize()).revenue.sum()
mm = mon.rev
vals = [(mm['2017-11-01'], mm['2017-01-01':'2017-10-01'].mean()), (mm['2017-11-01'], mm['2017-08-01':'2017-10-01'].mean()), (mm['2017-11-01'], mm['2017-12-01']),
        (d['2017-11-24'], d['2017-11-01':'2017-11-23'].mean()), (d['2017-11-20':'2017-11-26'].sum(), d['2017-10-23':'2017-11-19'].sum() / 4)]
t = pd.DataFrame({'k': range(5), 'revenue': [a for a, _ in vals], 'baseline_revenue': [b for _, b in vals]}); t['ratio'] = t.revenue / t.baseline_revenue
q = rd('q04'); q['k'] = range(5); cmp('q04 black friday', q, t, ['k'], ['revenue', 'baseline_revenue', 'ratio'])
# Q05 and Q07
first = S.groupby('customer_unique_id').order_purchase_timestamp.transform('min').dt.to_period('M').dt.to_timestamp()
a = pd.DataFrame({'cu': S.customer_unique_id, 'month': S.month, 'first': first})
t = a.groupby('month').apply(lambda z: pd.Series({'new_customers': z[z['first'] == z.name].cu.nunique(), 'returning_customers': z[z['first'] < z.name].cu.nunique(),
                                                  'returning_pct': 100 * z[z['first'] < z.name].cu.nunique() / z.cu.nunique()}), include_groups=False).reset_index()
q = rd('q05'); q['month'] = pd.to_datetime(q.month); cmp('q05 new vs returning', q, t, ['month'], ['new_customers', 'returning_customers', 'returning_pct'])
act = a.drop_duplicates(['cu', 'month']); act['months_since'] = (act.month.dt.year - act['first'].dt.year) * 12 + (act.month.dt.month - act['first'].dt.month)
size = a.drop_duplicates('cu').groupby('first').size().rename('cohort_size')
t = act.groupby(['first', 'months_since']).size().rename('active_customers').reset_index().rename(columns={'first': 'cohort'}).merge(size, left_on='cohort', right_index=True)
t['retention_pct'] = 100 * t.active_customers / t.cohort_size
q = rd('q07'); q['cohort'] = pd.to_datetime(q.cohort); cmp('q07 cohort retention', q, t, ['cohort', 'months_since'], ['active_customers', 'cohort_size', 'retention_pct'])
# Q06
t = cu.clip(upper=5).value_counts().rename_axis('orders_per_customer').reset_index(name='customers'); t['orders_per_customer'] = t.orders_per_customer.astype(str).replace('5', '5+')
t['pct_of_customers'] = 100 * t.customers / t.customers.sum(); q = rd('q06'); q['orders_per_customer'] = q.orders_per_customer.astype(str)
cmp('q06 repeat purchase', q, t, ['orders_per_customer'], ['customers', 'pct_of_customers'])
# Q08 RFM: NTILE splits ties arbitrarily, so segments are compared with a tolerance of 1% of customers
b = S[(S.n_items > 0) & ~S.order_status.isin(['canceled', 'unavailable'])]
b = b.groupby('customer_unique_id').agg(last=('order_purchase_timestamp', 'max'), frequency=('revenue', 'size'), monetary=('revenue', 'sum'))
snap = o.order_purchase_timestamp.max().normalize() + pd.Timedelta(days=1)
b['rec'] = (snap - b['last'].dt.normalize()).dt.days
def ntile(s, n=5):
    rk = s.rank(method='first'); return np.ceil(rk * n / len(s)).astype(int)
b['r'] = ntile(-b.rec); b['m'] = ntile(b.monetary); b['f'] = np.where(b.frequency == 1, 1, np.where(b.frequency == 2, 3, 5))
def seg(z):
    if z.f >= 3: return '1 Loyal and recent' if z.r >= 4 else '2 Loyal but lapsing'
    if z.r >= 4: return '3 Big recent one-timers' if z.m >= 4 else '4 Recent one-timers'
    if z.r <= 2: return '5 Big lapsed one-timers' if z.m >= 4 else '6 Lapsed one-timers'
    return '7 Middle'
b['segment'] = b.apply(seg, axis=1)
t = b.groupby('segment').agg(customers=('rec', 'size'), revenue=('monetary', 'sum')).reset_index()
q = rd('q08'); dev = (q.set_index('segment').customers - t.set_index('segment').customers).abs().max()
rows.append(dict(item='q08 rfm: total customers', sql=int(q.customers.sum()), pandas=len(b), diff=abs(int(q.customers.sum()) - len(b)), equal=int(q.customers.sum()) == len(b)))
rows.append(dict(item='q08 rfm: total revenue', sql=float(q.revenue.sum()), pandas=round(float(b.monetary.sum()), 2), diff=abs(float(q.revenue.sum()) - float(b.monetary.sum())), equal=abs(float(q.revenue.sum()) - float(b.monetary.sum())) < 0.05))
rows.append(dict(item='q08 rfm: largest segment size gap (customers; tie handling of NTILE)', sql=0, pandas=0, diff=float(dev), equal=dev <= 0.01 * len(b)))
# Q09
t = p.groupby('payment_type').agg(payment_records=('payment_value', 'size'), orders=('order_id', 'nunique'), value=('payment_value', 'sum'), avg_installments=('payment_installments', 'mean')).reset_index()
t['record_pct'] = 100 * t.payment_records / t.payment_records.sum(); t['value_pct'] = 100 * t.value / t.value.sum()
cmp('q09a payment types', rd('q09a'), t, ['payment_type'], ['payment_records', 'record_pct', 'orders', 'value', 'value_pct', 'avg_installments'])
bands = pd.cut(S.revenue.where(S.n_items > 0), [-1, 49.999999, 99.999999, 199.999999, 499.999999, 1e9], labels=['1 under R$50', '2 R$50-100', '3 R$100-200', '4 R$200-500', '5 R$500+'], right=True)
z = p.merge(bands.rename('price_band').to_frame(), left_on='order_id', right_index=True).dropna(subset=['price_band'])
cc = z[z.payment_type == 'credit_card']
t = z.groupby('price_band', observed=True).agg(orders=('order_id', 'nunique')).join(cc.groupby('price_band', observed=True).agg(credit_card_payments=('order_id', 'size'), avg_installments=('payment_installments', 'mean'))).reset_index()
t['pct_in_installments'] = cc.groupby('price_band', observed=True).payment_installments.apply(lambda s: 100 * (s > 1).mean()).values
t['price_band'] = t.price_band.astype(str); cmp('q09b installments by band', rd('q09b'), t, ['price_band'], ['orders', 'credit_card_payments', 'avg_installments', 'pct_in_installments'], 0.051)
t = p.groupby('order_id').payment_type.apply(lambda s: ' + '.join(sorted(set(s)))).value_counts().rename_axis('combo').reset_index(name='orders'); t['pct_of_orders'] = 100 * t.orders / t.orders.sum()
cmp('q09c payment combos', rd('q09c'), t, ['combo'], ['orders', 'pct_of_orders'])
# Q10, Q11
t = DV.groupby('customer_state').agg(delivered_orders=('days', 'size'), avg_days=('days', 'mean'), median_days=('days', 'median'), late_pct=('late', lambda s: 100 * s.mean())).reset_index().rename(columns={'customer_state': 'state'})
cmp('q10 delivery by state', rd('q10'), t, ['state'], ['delivered_orders', 'avg_days', 'median_days', 'late_pct'])
t = DV.groupby('month').agg(delivered_orders=('late', 'size'), late_orders=('late', 'sum'), late_pct=('late', lambda s: 100 * s.mean())).reset_index()
q = rd('q11a'); q['month'] = pd.to_datetime(q.month); cmp('q11a late by month', q, t, ['month'], ['delivered_orders', 'late_orders', 'late_pct'])
t = DV.groupby(['customer_state', 'month']).agg(delivered_orders=('late', 'size'), late_pct=('late', lambda s: 100 * s.mean())).reset_index().rename(columns={'customer_state': 'state'})
q = rd('q11b'); q['month'] = pd.to_datetime(q.month); cmp('q11b late by state and month', q, t, ['state', 'month'], ['delivered_orders', 'late_pct'])
# Q12
t = DR.assign(delivery=np.where(DR.late == 1, 'late', 'on time')).groupby('delivery').agg(orders=('late', 'size'), avg_review=('review_score', 'mean'),
        pct_1_2_stars=('review_score', lambda s: 100 * (s <= 2).mean()), pct_1_star=('review_score', lambda s: 100 * (s == 1).mean()), pct_5_stars=('review_score', lambda s: 100 * (s == 5).mean())).reset_index()
cmp('q12a review late vs on-time', rd('q12a'), t, ['delivery'], ['orders', 'avg_review', 'pct_1_2_stars', 'pct_1_star', 'pct_5_stars'], 0.0051)
W = S[S.review_score.notna()]
t = W.groupby('review_score').agg(orders=('late', 'size'), late_orders=('late', lambda s: int((s == 1).sum()))).reset_index()
t['pct'] = 100 * t.orders / t.orders.sum(); t['late_pct_within_score'] = 100 * t.late_orders / t.orders
cmp('q12b review distribution', rd('q12b'), t, ['review_score'], ['orders', 'pct', 'late_orders', 'late_pct_within_score'])
dd = (DR.order_delivered_customer_date.dt.normalize() - DR.order_estimated_delivery_date.dt.normalize()).dt.days
bk = np.select([dd <= -7, dd <= 0, dd <= 3, dd <= 7], ['1 a week or more early', '2 on time (0-6 days early)', '3 1-3 days late', '4 4-7 days late'], '5 more than 7 days late')
t = DR.assign(delay_bucket=bk).groupby('delay_bucket').agg(orders=('late', 'size'), avg_review=('review_score', 'mean'), pct_1_2_stars=('review_score', lambda s: 100 * (s <= 2).mean())).reset_index()
cmp('q12c review by delay', rd('q12c'), t, ['delay_bucket'], ['orders', 'avg_review', 'pct_1_2_stars'], 0.051)
# Q13, Q14
so = i.groupby(['seller_id', 'order_id']).price.sum().reset_index().merge(S[['review_score', 'late', 'deliv']], left_on='order_id', right_index=True).merge(sl[['seller_id', 'seller_state']], on='seller_id')
t = so.groupby(['seller_id', 'seller_state']).agg(orders=('order_id', 'size'), revenue=('price', 'sum'), avg_review=('review_score', 'mean'), late=('late', 'sum'), dl=('deliv', 'sum')).reset_index()
t['late_pct'] = 100 * t.late / t.dl.replace(0, np.nan)
top = t.sort_values('revenue', ascending=False).head(20).copy(); top['revenue_rank'] = top.revenue.rank(method='min', ascending=False)
cmp('q13a top sellers', rd('q13a'), top, ['seller_id'], ['revenue_rank', 'orders', 'revenue', 'avg_review', 'late_pct'])
t = t.sort_values('revenue', ascending=False).reset_index(drop=True); sizes = [len(t) // 10 + (1 if k < len(t) % 10 else 0) for k in range(10)]  # NTILE(10): the first (n mod 10) buckets get one extra row
t['decile'] = np.repeat(np.arange(1, 11), sizes)
t2 = t.groupby('decile').agg(sellers=('revenue', 'size'), revenue=('revenue', 'sum')).reset_index(); t2['revenue_share_pct'] = 100 * t2.revenue / t2.revenue.sum(); t2['cumulative_share_pct'] = t2.revenue_share_pct.cumsum()
cmp('q13b seller deciles', rd('q13b'), t2, ['decile'], ['sellers', 'revenue', 'revenue_share_pct', 'cumulative_share_pct'])
rk = t[(t.avg_review < 3) & (t.orders > 50)]
cmp('q14 seller risk list', rd('q14'), rk, ['seller_id'], ['orders', 'revenue', 'avg_review', 'late_pct'])
# Q15 to Q17
t = S[S.n_items == 0].groupby('order_status').size().rename('orders_without_items').reset_index()
cmp('q15 orders without items', rd('q15'), t, ['order_status'], ['orders_without_items'])
mm_ = S[(S.n_items > 0) & S.paid.notna() & ((S.paid - S.order_total).abs() > 1)].copy()
mm_['cause'] = np.select([(mm_.paid > mm_.order_total) & (mm_.maxinst > 1), mm_.paid > mm_.order_total, mm_.ntypes > 1], ['paid more, in installments (interest)', 'paid more, single payment', 'paid less, mixed payment types (voucher)'], 'paid less, one payment type')
t = mm_.assign(d=mm_.paid - mm_.order_total).groupby('cause').agg(orders=('d', 'size'), net_difference=('d', 'sum')).reset_index()
cmp('q16a payment mismatch causes', rd('q16a'), t, ['cause'], ['orders', 'net_difference'])
t = mm_.assign(difference=mm_.paid - mm_.order_total).assign(a=lambda z: z.difference.abs()).sort_values('a', ascending=False).head(10).reset_index()[['order_id', 'difference']]
cmp('q16b payment mismatch top 10', rd('q16b')[['order_id', 'difference']], t, ['order_id'], ['difference'])
t = o.groupby('order_status').size().rename('orders').reset_index(); t['pct'] = 100 * t.orders / t.orders.sum()
cmp('q17 order status', rd('q17'), t, ['order_status'], ['orders', 'pct'])

res = pd.DataFrame(rows); res.to_csv('checks/results/pandas_vs_sql.csv', index=False)
ok = int(res.equal.sum()); print(f'{ok} of {len(res)} comparisons equal')
print(res[~res.equal].to_string(index=False))
with open('checks/results/stat_tests.txt', 'w') as fh:
    fh.write('Statistical tests (pandas/scipy on the files in data/)\n')
    fh.write(f'Review score late vs on-time: mean {late_r.mean():.3f} (n={len(late_r)}) vs {ok_r.mean():.3f} (n={len(ok_r)}); Welch t = {welch.statistic:.2f}, p = {welch.pvalue:.3g}\n')
    fh.write(f'Spearman rho freight share vs review score: {rho:.4f}, p = {stats.spearmanr(fs, x.review_score)[1]:.3g} (n={len(x)})\n')
    fh.write(f'ANOVA delivery days across {DV.customer_state.nunique()} states: F = {anova.statistic:.1f}, p = {anova.pvalue:.3g}; SP {dstate["SP"]:.2f} days vs RR {dstate["RR"]:.2f} days\n')
print(open('checks/results/stat_tests.txt').read())
