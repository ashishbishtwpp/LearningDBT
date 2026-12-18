-- using variable in the jinja template


{% set name = 'Jhon Doe' %}


select * from {{ ref('lookup') }}
where customer_name = '{{ name }}'
