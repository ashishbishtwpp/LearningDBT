select 
* 
from
    {{ source('source', 'fact_sales') }}

-- dbt_tutorial_dev11.source.fact_sales 