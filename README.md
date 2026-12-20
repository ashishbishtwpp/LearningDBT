# Learning DBT

This repository contains an incremental dbt project that builds layered Databricks datasets using dbt Core and the Databricks adapter. The latest commit, `8be92c3` (`SCD and Snapshots`), adds the `items` source, a gold model that selects the latest record for each item, and a timestamp snapshot.

## Project architecture

The project follows a bronze/silver/gold structure:

```text
bisht_dbt/
├── models/
│   ├── bronze/       # Raw or lightly transformed source data
│   ├── silver/       # Enriched, joined, or aggregated datasets
│   ├── gold/         # Business-ready datasets
│   └── source/       # dbt source definitions
├── snapshots/        # Slowly changing dimension definitions
├── seeds/            # CSV reference data
├── macros/           # Reusable Jinja SQL macros
├── tests/            # Generic and singular tests
└── dbt_project.yml
```

The project name and dbt profile are both `bisht_dbt`. Model configurations in `dbt_project.yml` materialize bronze, silver, and gold models as tables. Seeds use the `bronze` schema.

## Prerequisites

- Python and the repository virtual environment
- dbt Core
- `dbt-databricks`
- Access to the Databricks workspace, SQL warehouse, catalog, and schemas used below
- A Databricks personal access token or another supported authentication method

From the repository root, dbt can normally be run with:

```bash
uv run dbt --version
```

## Databricks profile

The project profile should be named `bisht_dbt` and should match `dbt_project.yml`.

Example structure:

```yaml
bisht_dbt:
  outputs:
    dev:
      type: databricks
      catalog: dbt_tutorial_dev11
      schema: dbt_tutorial_dev11.source
      host: <workspace-host>
      http_path: <SQL-warehouse-http-path>
      threads: 1
      token: "{{ env_var('DBT_DATABRICKS_TOKEN') }}"
  target: dev
```

Keep `profiles.yml` local and do not commit it or credentials. `profiles.yml.example` is the safe template. One local profile can use a literal token, but an environment variable is preferable:

```bash
export DBT_DATABRICKS_TOKEN='<new-Databricks-token>'
cd bisht_dbt
uv run dbt debug --profiles-dir .
```

Run dbt commands from `bisht_dbt/`, or pass `--project-dir` and `--profiles-dir` explicitly.

## How the Databricks sources were created

dbt `sources.yml` declarations do **not** create tables or schemas. They describe tables that already exist in Databricks so dbt can refer to them safely.

In this project, [sources.yaml](models/source/sources.yaml) declares:

- source name: `source`
- database/catalog: `dbt_tutorial_dev11`
- schema: `source`
- tables including `dim_customer`, `dim_date`, `dim_product`, `dim_store`, `fact_returns`, `fact_sales`, and `items`

The Databricks SQL equivalent of that mapping is:

```sql
-- dbt will resolve this to dbt_tutorial_dev11.source.<table>
USE CATALOG dbt_tutorial_dev11;
USE SCHEMA source;

SHOW TABLES;
DESCRIBE TABLE items;
SELECT * FROM items LIMIT 100;
```

The tables can be created or populated using Databricks SQL outside dbt. For example, an items table could have been created and populated manually or by a notebook/pipeline:

```sql
CREATE TABLE IF NOT EXISTS dbt_tutorial_dev11.source.items (
    id STRING,
    item_name STRING,
    category STRING,
    updated_date TIMESTAMP
);

INSERT INTO dbt_tutorial_dev11.source.items
(id, item_name, category, updated_date)
VALUES
    ('1', 'Example item', 'Example category', current_timestamp());

SELECT *
FROM dbt_tutorial_dev11.source.items;
```

The exact Databricks table creation/loading SQL used for your existing environment may differ. dbt source definitions only need the physical catalog, schema, and table names to match. Verify them in Databricks, for example:

```sql
SELECT current_catalog(), current_schema();
SHOW TABLES IN dbt_tutorial_dev11.source;
DESCRIBE TABLE dbt_tutorial_dev11.source.items;
```

In a dbt model, a source is referenced as:

```jinja
{{ source('source', 'items') }}
```

This resolves to `dbt_tutorial_dev11.source.items` using the source configuration.

## Bronze, silver, and gold models

Bronze models are dbt models that reference source or seed data. Silver models enrich or join those datasets. Gold models create business-ready outputs.

The latest gold model, `source_gold_items`,:

1. Reads `dbt_tutorial_dev11.source.items`.
2. Uses `row_number()` partitioned by `id`, ordered by `updated_date DESC`.
3. Keeps only the row with rank `1`, selecting the latest item record for each ID.
4. Produces `id`, `item_name`, `category`, and `updated_date`.

The model is [source_gold_items.sql](models/gold/source_gold_items.sql).

One source duplicate is therefore handled before snapshotting:

- Partition key: `id`
- Ordering column: `updated_date`
- Current row filter: `deduplication_id = 1`

## What changed in commit `8be92c3`

Commit `8be92c3` (`SCD and Snapshots`) added:

- `items` to [sources.yaml](models/source/sources.yaml).
- [source_gold_items.sql](models/gold/source_gold_items.sql), which ranks source item records and retains the latest row per `id`.
- [gold_item.yml](snapshots/gold_item.yml), a timestamp snapshot of `source_gold_items`.

The snapshot is configured to persist SCD Type 2 history for the gold items model.

## What a snapshot does

A dbt snapshot is based on a dbt relation and records changes over time. It is not a Databricks SQL `CREATE SNAPSHOT` in this project; it is dbt logic that creates and updates a dbt-managed history table.

[gold_item.yml](snapshots/gold_item.yml) configures:

- Snapshot name: `gold_item`
- Source relation: `ref('source_gold_items')`
- Target database: `dbt_tutorial_dev11`
- Target schema: `gold`
- Unique key: `id`
- Strategy: `timestamp`
- Change timestamp: `updated_date`
- Current-record end date: `9999-12-31` through `dbt_valid_to_current`

With a timestamp strategy, dbt compares `updated_date` for each `id`. If a record's timestamp or non-key values change, dbt closes the previous snapshot row and inserts a new one. Default snapshot metadata generally includes:

- `dbt_scd_id`
- `dbt_updated_at`
- `dbt_valid_from`
- `dbt_valid_to`

This project's `dbt_valid_to_current` setting asks dbt to use `9999-12-31` for the current record's `dbt_valid_to` instead of a null value. It is configured for the Databricks adapter using `to_date('9999-12-31')`.

## Running the project

Run the following from `bisht_dbt/`:

```bash
# Parse project and source/snapshot YAML
uv run dbt parse --profiles-dir .

# Test profile and Databricks connectivity
uv run dbt debug --profiles-dir .

# Build models
uv run dbt run --profiles-dir .

# Run tests
uv run dbt test --profiles-dir .

# Create or update the gold_item snapshot
uv run dbt snapshot --profiles-dir .
```

Useful focused commands:

```bash
uv run dbt run --profiles-dir . --select source_gold_items
uv run dbt snapshot --profiles-dir . --select gold_item
uv run dbt test --profiles-dir . --select source_gold_items
```

If dbt is already installed directly in the active environment, remove `uv run`:

```bash
dbt debug --profiles-dir .
dbt run --profiles-dir .
dbt snapshot --profiles-dir .
```

## Snapshot workflow

1. Load or update rows in `dbt_tutorial_dev11.source.items`.
2. Run `source_gold_items` so dbt builds or refreshes the deduplicated gold relation.
3. Run `dbt snapshot --select gold_item`.
4. On the first run, dbt creates the snapshot table and inserts current records.
5. Change an item's category or name and advance `updated_date`, then run the snapshot again.
6. Query the snapshot history in Databricks:

```sql
SELECT *
FROM dbt_tutorial_dev11.gold.gold_item
WHERE id = '<item-id>'
ORDER BY dbt_valid_from;
```

For a Databricks table, the exact target relation may be affected by dbt naming/schema behavior and adapter settings. Confirm the generated relation with dbt logs or:

```sql
SHOW TABLES IN dbt_tutorial_dev11.gold;
```

Because `gold_item` uses `updated_at: updated_date`, source changes must advance `updated_date`; a changed payload with an unchanged timestamp may not be detected by this timestamp strategy.

## Querying snapshots in Databricks

Current records can be queried with:

```sql
SELECT *
FROM dbt_tutorial_dev11.gold.gold_item
WHERE dbt_valid_to = to_date('9999-12-31');
```

Historical records can be queried with:

```sql
SELECT *
FROM dbt_tutorial_dev11.gold.gold_item
WHERE id = '<item-id>'
ORDER BY dbt_valid_from;
```

To see a record as it existed on a date:

```sql
SELECT *
FROM dbt_tutorial_dev11.gold.gold_item
WHERE id = '<item-id>'
  AND dbt_valid_from <= TIMESTAMP('<timestamp>')
  AND (dbt_valid_to > TIMESTAMP('<timestamp>')
       OR dbt_valid_to = to_date('9999-12-31'));
```

Adapt table and schema names to dbt's actual compiled relation if its generated schema differs.

## Common checks

- `dbt parse`: checks project YAML and Jinja parsing.
- `dbt compile`: renders SQL without necessarily running it.
- `dbt run`: builds models.
- `dbt snapshot`: builds/updates snapshots.
- `dbt test`: runs configured tests.

If dbt cannot find a source table:

1. Confirm catalog/schema/table names in Databricks.
2. Confirm the dbt profile catalog and permissions.
3. Run `DESCRIBE TABLE dbt_tutorial_dev11.source.items`.
4. Confirm `source('source', 'items')` matches `sources.yaml`.

If dbt cannot find `updated_date` or `item_name`, inspect the source schema:

```sql
DESCRIBE TABLE dbt_tutorial_dev11.source.items;
```
