import csv, os, sys
from tableauhyperapi import HyperProcess, Telemetry, Connection, CreateMode, TableDefinition, TableName, SqlType, escape_string_literal

folder = sys.argv[1]
spec = {
    'monthly_sales': [('month', SqlType.date()), ('orders', SqlType.big_int()), ('revenue', SqlType.double()), ('aov', SqlType.double())],
    'top_categories': [('category', SqlType.text()), ('revenue', SqlType.double()), ('units', SqlType.big_int()), ('orders', SqlType.big_int())],
    'delivery_by_state': [('state', SqlType.text()), ('delivered_orders', SqlType.big_int()), ('avg_days', SqlType.double()), ('median_days', SqlType.big_int()), ('late_pct', SqlType.double())],
    'review_by_delay': [('delay_bucket', SqlType.text()), ('orders', SqlType.big_int()), ('avg_review', SqlType.double()), ('pct_1_2_stars', SqlType.double())],
}
with HyperProcess(Telemetry.DO_NOT_SEND_USAGE_DATA_TO_TABLEAU) as hp:
    for name, cols in spec.items():
        path = os.path.join(folder, name + '.hyper')
        with Connection(hp.endpoint, path, CreateMode.CREATE_AND_REPLACE) as c:
            c.catalog.create_schema('Extract')
            td = TableDefinition(TableName('Extract', 'Extract'), [TableDefinition.Column(n, t) for n, t in cols])
            c.catalog.create_table(td)
            n = c.execute_command(f"COPY {td.table_name} FROM {escape_string_literal(os.path.join(folder, name + '.csv'))} WITH (FORMAT CSV, HEADER)")
            print(name, n, 'rows')
