"""Draws the pictures in images/ from the result CSVs in results/ (run from the repo root: python3 charts/make_charts.py)."""
import numpy as np, pandas as pd
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter

R, I = 'results/', 'images/'
BLUE, TEAL, ORANGE, RED, GREY, DARK = '#2b6cb0', '#2c9c8b', '#e8833a', '#c53030', '#a0aec0', '#1a202c'
plt.rcParams.update({'font.family': 'DejaVu Sans', 'axes.spines.top': False, 'axes.spines.right': False, 'axes.titleweight': 'bold',
                     'axes.titlesize': 13, 'axes.edgecolor': '#cbd5e0', 'axes.labelcolor': '#4a5568', 'xtick.color': '#4a5568', 'ytick.color': '#4a5568'})
META = {'Author': 'KyRo7777', 'Title': 'Olist e-commerce SQL analysis', 'Software': None}
def save(fig, name):
    fig.savefig(I + name, dpi=110, facecolor='white', bbox_inches='tight', metadata=META); plt.close(fig)
def rd(f):
    import glob; return pd.read_csv(glob.glob(R + f + '*.csv')[0])
money_m = FuncFormatter(lambda v, _: 'R$0' if v == 0 else f'R${v/1e6:.1f}M'); money_k = FuncFormatter(lambda v, _: f'R${v/1e3:.0f}K')

m = rd('q01'); m['month'] = pd.to_datetime(m.month)
m = m[(m.month >= '2017-01-01') & (m.month <= '2018-08-01')]   # Sep 2016 - Dec 2016 and Sep-Oct 2018 are a handful of orders
cat = rd('q02').sort_values('revenue').tail(10)
st = rd('q03a'); dl = rd('q10'); rv = rd('q12c'); rfm = rd('q08'); pay = rd('q09a'); band = rd('q09b'); dec = rd('q13b'); gc = rd('guide_checks')
coh = rd('q07'); coh['cohort'] = pd.to_datetime(coh.cohort); rep = rd('q06')
kpi = dict(revenue=m.revenue.sum() + rd('q01').query("month < '2017-01-01' or month > '2018-08-01'").revenue.sum(),
           orders=int(rd('q01').orders.sum()))
live = gc.set_index('id').live_value

def monthly(ax):
    ax.bar(m.month, m.revenue, width=22, color=BLUE, label='Revenue (left axis)')
    ax.yaxis.set_major_formatter(money_m); ax.set_ylabel('Revenue per month')
    import matplotlib.dates as mdates
    ax.xaxis.set_major_locator(mdates.MonthLocator(interval=3)); ax.xaxis.set_major_formatter(mdates.DateFormatter('%b %Y')); ax.set_ylim(0, m.revenue.max() * 1.35)
    ax2 = ax.twinx(); ax2.plot(m.month, m.orders, color=ORANGE, lw=2.2, label='Orders (right axis)'); ax2.set_ylabel('Orders per month'); ax2.spines['right'].set_visible(True)
    ax2.set_ylim(0, m.orders.max() * 1.15)
    h1, l1 = ax.get_legend_handles_labels(); h2, l2 = ax2.get_legend_handles_labels(); ax.legend(h1 + h2, l1 + l2, loc='upper left', frameon=False, fontsize=9)
    nov = m[m.month == '2017-11-01'].iloc[0]
    ax.annotate('Black Friday month\n' + f'{int(nov.orders):,} orders', (nov.month, nov.revenue), xytext=(0.04, 0.68), textcoords='axes fraction', fontsize=9, color=DARK,
                arrowprops=dict(arrowstyle='->', color=GREY))
    ax.set_title('Revenue and orders per month (Jan 2017 - Aug 2018)')
def categories(ax):
    ax.barh(cat.category, cat.revenue, color=[ORANGE if i >= 7 else BLUE for i in range(len(cat))])
    for y, v in enumerate(cat.revenue): ax.text(v, y, f'  R${v/1e6:.2f}M', va='center', fontsize=9, color=DARK)
    ax.xaxis.set_major_formatter(money_m); ax.set_xlim(0, cat.revenue.max() * 1.22); ax.set_title('Top 10 categories by revenue')
def delivery(ax):
    d = dl.sort_values('avg_days')
    north = ['AC', 'AM', 'AP', 'PA', 'RO', 'RR', 'TO']
    ax.bar(d.state, d.avg_days, color=[RED if s in north else BLUE for s in d.state])
    from matplotlib.patches import Patch
    ax.axhline(12.1, color='#4a5568', ls='--', lw=1.2)
    ax.legend(handles=[plt.Line2D([0], [0], color='#4a5568', ls='--', lw=1.2, label='National average: 12.1 days'), Patch(color=BLUE, label='Other states'), Patch(color=RED, label='Northern states')], loc='upper left', frameon=False, fontsize=9)
    ax.set_ylabel('Average days to deliver'); ax.set_title('Average delivery time by customer state'); ax.tick_params(axis='x', labelsize=8)
def reviews(ax):
    ax.bar(rv.delay_bucket.str[2:].str.replace(' (0-6 days early)', '', regex=False), rv.avg_review, color=[BLUE, BLUE, ORANGE, RED, RED])
    for x, (v, n) in enumerate(zip(rv.avg_review, rv.orders)): ax.text(x, v + 0.05, f'{v:.2f}\n({n:,} orders)', ha='center', fontsize=8.5, color=DARK)
    ax.set_ylim(0, 5.4); ax.set_ylabel('Average review score'); ax.set_title('Review score by delivery vs estimate'); ax.tick_params(axis='x', labelsize=8.5)
    plt.setp(ax.get_xticklabels(), rotation=12)

# hero
fig = plt.figure(figsize=(16, 10.5)); fig.patch.set_facecolor('white')
fig.text(0.04, 0.965, 'Olist e-commerce: business analysis in SQL', fontsize=22, fontweight='bold', color=DARK, va='top')
fig.text(0.04, 0.925, '99,441 orders, Sep 2016 - Oct 2018, PostgreSQL 16, every number is a live query', fontsize=12, color='#4a5568', va='top')
cards = [('Revenue', f'R${float(live["O1"]):.2f}M'), ('Orders', f'{int(float(live["O3"])):,}'), ('Avg order value', f'R${float(live["O4b"]):.0f}'),
         ('Repeat buyers', f'{float(live["O13"]):.1f}%'), ('Avg delivery', f'{float(live["O15a"]):.1f} days'), ('Late deliveries', f'{float(live["O15b"]):.1f}%')]
for k, (lab, val) in enumerate(cards):
    x = 0.04 + k * 0.16
    fig.patches.append(plt.Rectangle((x, 0.80), 0.148, 0.085, transform=fig.transFigure, color='#edf2f7', zorder=0))
    fig.text(x + 0.01, 0.865, lab, fontsize=10, color='#4a5568', va='top'); fig.text(x + 0.01, 0.835, val, fontsize=19, fontweight='bold', color=DARK, va='top')
gs = fig.add_gridspec(2, 2, left=0.06, right=0.97, top=0.755, bottom=0.07, hspace=0.38, wspace=0.42)
monthly(fig.add_subplot(gs[0, 0])); categories(fig.add_subplot(gs[0, 1])); delivery(fig.add_subplot(gs[1, 0])); reviews(fig.add_subplot(gs[1, 1]))
save(fig, '00_hero.png')

for fn, name, size in ((monthly, '01_monthly_revenue.png', (11, 5.5)), (categories, '02_top_categories.png', (10, 5.5)),
                       (delivery, '05_delivery_by_state.png', (12, 5.5)), (reviews, '06_review_by_delay.png', (10, 5.5))):
    fig, ax = plt.subplots(figsize=size); fn(ax); save(fig, name)

# 03 revenue by state
fig, ax = plt.subplots(figsize=(11, 5.5)); s = st.head(12)
ax.bar(s.state, s.revenue, color=[ORANGE if x in ('SP', 'RJ', 'MG') else BLUE for x in s.state]); ax.yaxis.set_major_formatter(money_m); ax.set_ylabel('Revenue')
ax2 = ax.twinx(); ax2.plot(s.state, s.cumulative_share_pct, color=DARK, marker='o', lw=1.8); ax2.set_ylim(0, 105); ax2.set_ylabel('Cumulative share of revenue (%)'); ax2.spines['right'].set_visible(True)
for x, v in zip(s.state[:3], s.cumulative_share_pct[:3]): ax2.annotate(f'{v:.0f}%', (x, v), xytext=(7, 9), textcoords='offset points', fontsize=9)
ax.set_title('Revenue by customer state: SP + RJ + MG = 63%'); save(fig, '03_revenue_by_state.png')

# 04 cohort retention heatmap (months 1-12, cohorts with at least 500 customers)
c = coh[(coh.cohort_size >= 500) & (coh.months_since.between(1, 12))].pivot(index='cohort', columns='months_since', values='retention_pct')
fig, ax = plt.subplots(figsize=(11, 6)); im = ax.imshow(c.values, cmap='Blues', vmin=0, vmax=1.2, aspect='auto')
ax.set_xticks(range(c.shape[1])); ax.set_xticklabels(c.columns); ax.set_yticks(range(c.shape[0])); ax.set_yticklabels(c.index.strftime('%b %Y'))
for yy in range(c.shape[0]):
    for xx in range(c.shape[1]):
        v = c.values[yy, xx]
        if not np.isnan(v): ax.text(xx, yy, f'{v:.2f}', ha='center', va='center', fontsize=8, color='white' if v > 0.7 else DARK)
ax.set_xlabel('Months since first order'); ax.set_ylabel('First-order month'); ax.set_title('Cohort retention (% of the cohort ordering again): almost nobody comes back')
fig.colorbar(im, ax=ax, label='% of cohort'); save(fig, '04_cohort_retention.png')

# 07 RFM
fig, ax = plt.subplots(figsize=(11, 5.5)); r = rfm.copy(); r['label'] = r.segment.str[2:]; x = np.arange(len(r)); w = 0.38
ax.bar(x - w / 2, r.customer_pct, w, color=BLUE, label='% of customers'); ax.bar(x + w / 2, r.revenue_pct, w, color=ORANGE, label='% of revenue')
for xx, (a_, b_) in enumerate(zip(r.customer_pct, r.revenue_pct)):
    ax.text(xx - w / 2, a_ + 0.4, f'{a_:.0f}%', ha='center', fontsize=8); ax.text(xx + w / 2, b_ + 0.4, f'{b_:.0f}%', ha='center', fontsize=8)
ax.set_xticks(x); ax.set_xticklabels(r.label, rotation=18, ha='right', fontsize=9); ax.set_ylabel('%'); ax.legend(frameon=False); ax.set_title('RFM segments: share of customers vs share of revenue')
save(fig, '07_rfm_segments.png')

# 08 payments
fig, (a1, a2) = plt.subplots(1, 2, figsize=(12, 5)); p = pay[pay.payment_type != 'not_defined']
a1.bar(p.payment_type.str.replace('_', ' '), p.record_pct, color=[BLUE, TEAL, ORANGE, GREY]); a1.set_ylabel('% of payment records'); a1.set_title('Payment type')
for xx, v in enumerate(p.record_pct): a1.text(xx, v + 1, f'{v:.1f}%', ha='center', fontsize=9)
a2.bar(band.price_band.str[2:], band.avg_installments, color=BLUE); a2.set_ylabel('Average installments (credit card)'); a2.set_title('Installments grow with order value')
for xx, v in enumerate(band.avg_installments): a2.text(xx, v + 0.1, f'{v:.1f}', ha='center', fontsize=9)
plt.setp(a2.get_xticklabels(), rotation=12); save(fig, '08_payments.png')

# 09 seller concentration
fig, ax = plt.subplots(figsize=(10, 5.5)); ax.bar(dec.decile, dec.revenue_share_pct, color=BLUE); ax.set_xticks(dec.decile)
ax.set_xlabel('Seller decile by revenue (1 = top 10% of sellers)'); ax.set_ylabel('% of revenue')
ax2 = ax.twinx(); ax2.plot(dec.decile, dec.cumulative_share_pct, color=ORANGE, marker='o'); ax2.set_ylim(0, 105); ax2.spines['right'].set_visible(True); ax2.set_ylabel('Cumulative %')
ax.text(1, dec.revenue_share_pct.iloc[0] + 1, f'{dec.revenue_share_pct.iloc[0]:.1f}%', ha='center', fontsize=10, fontweight='bold'); ax.set_title(f'Seller concentration: the top 10% of sellers make {dec.revenue_share_pct.iloc[0]:.1f}% of revenue')
save(fig, '09_seller_concentration.png')

# 10 guide check summary
fig, ax = plt.subplots(figsize=(11, 5.2)); stt = gc.status.value_counts(); sec = gc.groupby(['section', 'status']).size().unstack(fill_value=0)
sec = sec.reindex(['Integrity', 'Table rows', 'Cleaning', 'Statistics', 'Observations', 'Recommendations'])
bottom = np.zeros(len(sec))
for s_, col in (('MATCH', TEAL), ('DIFFERENT', RED), ('INFO', GREY)):
    if s_ in sec: ax.barh(sec.index, sec[s_], left=bottom, color=col, label=s_); bottom += sec[s_].values
ax.invert_yaxis(); ax.legend(frameon=False, loc='lower right'); ax.set_xlabel('Number of guide values checked')
ax.set_title(f'Guide values vs live queries: {stt.get("MATCH", 0)} match, {stt.get("DIFFERENT", 0)} differ, {stt.get("INFO", 0)} statistics only'); save(fig, '10_guide_checks.png')
print('charts written')
