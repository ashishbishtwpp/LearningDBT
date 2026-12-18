-- using else if in the jinja template


{% set environment = 'production' %}

select * from {{ ref('lookup') }}

{% if environment == 'production' %}
WHERE customer_id = '1'
{% else %}
WHERE customer_id = '2'
{% endif %}