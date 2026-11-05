/* =====================================================================
   PARTE 1 — Construção da tabela de modelagem (abt_fraude)
   Dialeto: BigQuery (GoogleSQL)
   Grão: 1 linha por transação · alvo: 150.000 linhas × 20 colunas
   ===================================================================== */

-- Entram só as 4 tabelas no grão de transação; dim_paises e dim_categorias
-- não contribuem com nenhuma coluna do alvo (são usadas na Parte 2).
-- INNER JOIN por id_transacao: as 4 tabelas têm 1 linha por transação.
-- Colunas listadas explicitamente para respeitar a ordem do alvo e deixar
-- de fora metadados (versao_api, canal_venda, experimento, moeda_calculo...).
CREATE OR REPLACE TABLE `unipds-512411.Projeto_DeteccaoFraude.abt_fraude` AS
SELECT
    cb.score_1,
    cb.score_2,
    fi.score_3,
    cb.score_4,
    cb.score_5,
    fi.score_6,
    t.pais,
    cb.score_7,
    t.produto,
    t.categoria_produto,
    mo.score_8,
    fi.score_9,
    fi.score_10,
    t.entrega_doc_1,
    t.entrega_doc_2,
    t.entrega_doc_3,
    t.data_compra,
    t.valor_compra,
    mo.score_fraude_modelo,
    mo.fraude
FROM `unipds-512411.Projeto_DeteccaoFraude.transacoes` t
JOIN `unipds-512411.Projeto_DeteccaoFraude.scores_comportamentais` cb ON cb.id_transacao = t.id_transacao
JOIN `unipds-512411.Projeto_DeteccaoFraude.scores_financeiros`     fi ON fi.id_transacao = t.id_transacao
JOIN `unipds-512411.Projeto_DeteccaoFraude.scores_modelo`          mo ON mo.id_transacao = t.id_transacao
-- Transações de teste não são comportamento real e contaminariam o treino.
-- is_teste não tem nulos na base (150.000 = 0, 200 = 1): 150.200 -> 150.000.
WHERE t.is_teste = 0;


-- Aceite
SELECT COUNT(*) AS linhas
FROM `unipds-512411.Projeto_DeteccaoFraude.abt_fraude`;                    -- 150000

SELECT COUNT(*) AS colunas
FROM `unipds-512411.Projeto_DeteccaoFraude.INFORMATION_SCHEMA.COLUMNS`
WHERE table_name = 'abt_fraude';                                           -- 20
