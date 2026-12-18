-- using loop in the jinja template


{% set apples=['red', 'green', 'yellow','pink', 'orange', 'blue', 'purple'] %}

{%- for column in apples -%}
    {{column}}
{% endfor %}

