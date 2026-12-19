WITH sales AS
(
    SELECT
        sales_id,
        product_sk,
        customer_sk,
        gross_amount,
        {{ multiply('unit_price', 'quantity') }} as calculated_gross_amount,
        payment_method
    FROM
        {{ ref('bronze_sales') }}
),

bronze_products AS
(
    SELECT
        product_sk,
        category
    FROM
        {{ ref('bronze_product') }}
),

customer AS
(
    SELECT
        customer_sk,
        gender
    FROM
        {{ ref('bronze_customer') }}
),

join_query as (
    SELECT
        s.sales_id,
        s.gross_amount,
        s.payment_method,
        p.category,
        c.gender
    FROM
        sales s
    LEFT JOIN
        bronze_products p
        ON s.product_sk = p.product_sk
    LEFT JOIN
        customer c
        ON s.customer_sk = c.customer_sk
)
SELECT
    category,
    gender,
    SUM(j.gross_amount) AS total_sales
FROM
    join_query AS j
GROUP BY
    category,
    gender
ORDER BY
    total_sales DESC