/* =====================================================================
   PARTE 2 — Análise de fraude
   Base: abt_fraude (150.000 transações) · Dialeto: BigQuery (GoogleSQL)
   Convenção: taxa de fraude = 100 × AVG(fraude), válido porque fraude é 0/1.
   Fraude é rara (~5%): comparamos taxas, não contagens, e exigimos
   volume mínimo de 1.000 transações por segmento para evitar ruído.
   ===================================================================== */


/* ---------------------------------------------------------------------
   1) TAMANHO DO PROBLEMA
   Quão comum é a fraude e quanto dinheiro está exposto?
   --------------------------------------------------------------------- */
SELECT
    COUNT(*)                                                    AS transacoes,
    SUM(fraude)                                                 AS fraudes,
    ROUND(100 * AVG(fraude), 2)                                 AS taxa_fraude_pct,
    ROUND(SUM(IF(fraude = 1, valor_compra, 0)), 2)              AS valor_exposto,
    ROUND(AVG(IF(fraude = 1, valor_compra, NULL)), 2)           AS ticket_medio_fraude,
    ROUND(AVG(valor_compra), 2)                                 AS ticket_medio_geral,
    COUNTIF(valor_compra IS NULL)                               AS valor_nulo
FROM `unipds-512411.Projeto_DeteccaoFraude.abt_fraude`;


/* ---------------------------------------------------------------------
   2) FAIXA DE VALOR — risco (taxa) vs. dinheiro (valor exposto)
   A faixa com maior taxa não é necessariamente a que concentra mais perda.
   Nulos ganham faixa própria em vez de cair escondidos na última.
   --------------------------------------------------------------------- */
WITH base AS (
    SELECT
        CASE
            WHEN valor_compra <  100 THEN '1) ate 100'
            WHEN valor_compra <  500 THEN '2) 100-500'
            WHEN valor_compra >= 500 THEN '3) acima de 500'
            ELSE                          '4) valor nulo'
        END AS faixa_valor,
        fraude,
        valor_compra
    FROM `unipds-512411.Projeto_DeteccaoFraude.abt_fraude`
)
SELECT
    faixa_valor,
    COUNT(*)                                                              AS transacoes,
    SUM(fraude)                                                           AS fraudes,
    ROUND(100 * AVG(fraude), 2)                                           AS taxa_fraude_pct,
    ROUND(100 * SUM(fraude) / SUM(SUM(fraude)) OVER (), 1)                AS pct_dos_casos,
    ROUND(SUM(IF(fraude = 1, valor_compra, 0)), 2)                        AS valor_exposto,
    ROUND(100 * SUM(IF(fraude = 1, valor_compra, 0))
              / SUM(SUM(IF(fraude = 1, valor_compra, 0))) OVER (), 1)     AS pct_do_valor,
    ROUND(SAFE_DIVIDE(SUM(IF(fraude = 1, valor_compra, 0)), SUM(fraude)), 2) AS perda_media_por_fraude
FROM base
GROUP BY faixa_valor
ORDER BY faixa_valor;


/* ---------------------------------------------------------------------
   3) PAÍS  (dim_paises dá nome e região)
   LEFT JOIN para não perder transações de siglas sem cadastro.
   --------------------------------------------------------------------- */
SELECT
    a.pais,
    COALESCE(p.nome_pais, '(sem cadastro)')  AS nome_pais,
    p.regiao,
    COUNT(*)                                 AS transacoes,
    ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_volume,
    ROUND(100 * AVG(a.fraude), 2)            AS taxa_fraude_pct
FROM `unipds-512411.Projeto_DeteccaoFraude.abt_fraude` a
LEFT JOIN `unipds-512411.Projeto_DeteccaoFraude.dim_paises` p ON p.sigla_pais = a.pais
GROUP BY 1, 2, 3
HAVING COUNT(*) >= 1000
ORDER BY taxa_fraude_pct DESC;


/* ---------------------------------------------------------------------
   4) CATEGORIA — o risco cadastrado bate com a realidade?
   Compara nivel_risco_categoria (cadastro) com a taxa observada.
   --------------------------------------------------------------------- */
SELECT
    COALESCE(c.nivel_risco_categoria, '(sem cadastro)') AS nivel_risco_categoria,
    COUNT(*)                                            AS transacoes,
    ROUND(100 * AVG(a.fraude), 2)                       AS taxa_fraude_pct
FROM `unipds-512411.Projeto_DeteccaoFraude.abt_fraude` a
LEFT JOIN `unipds-512411.Projeto_DeteccaoFraude.dim_categorias` c ON c.id_categoria = a.categoria_produto
GROUP BY 1
ORDER BY taxa_fraude_pct DESC;

-- 4b) Departamentos com maior taxa (piso de volume)
SELECT
    COALESCE(c.departamento, '(sem cadastro)')  AS departamento,
    COUNT(*)                                    AS transacoes,
    ROUND(100 * AVG(a.fraude), 2)               AS taxa_fraude_pct
FROM `unipds-512411.Projeto_DeteccaoFraude.abt_fraude` a
LEFT JOIN `unipds-512411.Projeto_DeteccaoFraude.dim_categorias` c ON c.id_categoria = a.categoria_produto
GROUP BY 1
HAVING COUNT(*) >= 1000
ORDER BY taxa_fraude_pct DESC;


/* ---------------------------------------------------------------------
   5) O SCORE DO MODELO ORDENA RISCO?  (decis com NTILE)
   Se o score funciona, a taxa sobe de forma consistente do decil 1 ao 10.
   --------------------------------------------------------------------- */
WITH decis AS (
    SELECT
        fraude,
        score_fraude_modelo,
        NTILE(10) OVER (ORDER BY score_fraude_modelo) AS decil
    FROM `unipds-512411.Projeto_DeteccaoFraude.abt_fraude`
)
SELECT
    decil,
    MIN(score_fraude_modelo)       AS score_min,
    MAX(score_fraude_modelo)       AS score_max,
    COUNT(*)                       AS transacoes,
    ROUND(100 * AVG(fraude), 2)    AS taxa_fraude_pct
FROM decis
GROUP BY decil
ORDER BY decil;


/* ---------------------------------------------------------------------
   6) CURVA DE CAPTURA — quanto da fraude pego revisando os X% de maior score?
   Traduz o score em decisão operacional (tamanho da fila de revisão).
   --------------------------------------------------------------------- */
WITH por_decil AS (
    SELECT
        NTILE(10) OVER (ORDER BY score_fraude_modelo DESC) AS decil_top,
        fraude
    FROM `unipds-512411.Projeto_DeteccaoFraude.abt_fraude`
),
agg AS (
    SELECT decil_top, SUM(fraude) AS fraudes
    FROM por_decil
    GROUP BY decil_top
)
SELECT
    decil_top * 10                                                          AS pct_fila_revisada,
    SUM(fraudes) OVER (ORDER BY decil_top)                                  AS fraudes_capturadas,
    ROUND(100 * SUM(fraudes) OVER (ORDER BY decil_top) / SUM(fraudes) OVER (), 1) AS pct_fraude_capturada
FROM agg
ORDER BY decil_top;


/* ---------------------------------------------------------------------
   7) TEMPO — há tendência ou sazonalidade?
   DATE() funciona tanto se data_compra for DATETIME quanto TIMESTAMP.
   --------------------------------------------------------------------- */
SELECT
    DATE_TRUNC(DATE(data_compra), MONTH)  AS mes,
    COUNT(*)                              AS transacoes,
    ROUND(100 * AVG(fraude), 2)           AS taxa_fraude_pct
FROM `unipds-512411.Projeto_DeteccaoFraude.abt_fraude`
GROUP BY mes
ORDER BY mes;


/* ---------------------------------------------------------------------
   8) PONTO CEGO DO MODELO — quem é a fraude de score baixo?
   Decis 1-3 (score < 28) concentram ~21% da fraude, mais que os decis 4-7.
   Compara o perfil dessas fraudes com as de score alto e com as legítimas.
   Cortes aproximados pelos limites de decil da query 5.
   --------------------------------------------------------------------- */
SELECT
    CASE
        WHEN score_fraude_modelo < 28 THEN '1) baixo (dec 1-3)'
        WHEN score_fraude_modelo < 68 THEN '2) meio (dec 4-7)'
        ELSE                               '3) alto (dec 8-10)'
    END                                                AS faixa_score,
    fraude,
    COUNT(*)                                           AS transacoes,
    ROUND(AVG(valor_compra), 2)                        AS ticket_medio,
    ROUND(100 * COUNTIF(valor_compra >= 100) / COUNT(*), 1) AS pct_acima_100,
    ROUND(100 * COUNTIF(pais = 'BR') / COUNT(*), 1)    AS pct_brasil,
    ROUND(100 * COUNTIF(pais = 'AR') / COUNT(*), 1)    AS pct_argentina
FROM `unipds-512411.Projeto_DeteccaoFraude.abt_fraude`
GROUP BY 1, 2
ORDER BY 1, 2;
