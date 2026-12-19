with ranked_items as (
    select
        *,
        row_number() over (
            partition by id
            order by updated_date desc
        ) as deduplication_id
    from {{ source('source', 'items') }}
)
select
    id,
    item_name,
    category,
    updated_date
from ranked_items
 where deduplication_id = 1
