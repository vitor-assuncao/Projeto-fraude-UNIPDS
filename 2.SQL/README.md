# Detecção de Fraude em Transações com SQL

Reconstrução de uma tabela de modelagem de fraude em SQL (BigQuery) e análise dos principais fatores de risco, incluindo uma avaliação do modelo de score já em produção.

> **Insight central:** o score atual é excelente no topo (revisar os 30% de maior score captura **70%** da fraude), mas tem um **ponto cego**: **21% de toda a fraude recebe score baixo**, e o valor da compra ajuda a recuperar parte dela.

📄 **Relatório completo**, com gráficos e análise seção a seção: [`relatorios/relatorio_fraude.md`](relatorios/relatorio_fraude.md) · versão em PDF: [`relatorios/relatorio_fraude.pdf`](relatorios/relatorio_fraude.pdf)
🎯 **Apresentação executiva:** [`apresentacao/insights_fraude.pptx`](apresentacao/insights_fraude.pptx)

---

## Contexto do problema

Fraude é uma classe rara: **5%** das transações. O time de risco precisa de duas coisas: uma **base de treino** unificada para modelar fraude e um **diagnóstico** de onde o risco se concentra, para decidir onde investir no próximo trimestre (regras, novo modelo ou revisão manual).

---

## Dados

São seis tabelas brutas em CSV. A chave entre as tabelas de transação é `id_transacao`.

| Tabela | Grão | Papel |
|---|---|---|
| `transacoes` | 1 linha / transação | Atributos da compra (valor, país, produto, data) e flag `is_teste` |
| `scores_comportamentais` | 1 linha / transação | Features `score_1, 2, 4, 5, 7` |
| `scores_financeiros` | 1 linha / transação | Features `score_3, 6, 9, 10` |
| `scores_modelo` | 1 linha / transação | `score_8`, score do modelo atual e rótulo `fraude` |
| `dim_paises` | 1 linha / país | Nome e região (só usada na análise) |
| `dim_categorias` | 1 linha / categoria | Departamento e risco cadastrado (só usada na análise) |

**Volume:** 150.200 linhas em cada tabela de transação, 57 países e 8.374 categorias. `pais` se liga a `dim_paises.sigla_pais`, e `categoria_produto` a `dim_categorias.id_categoria`. As features `score_1` a `score_10` são anonimizadas.

Os CSVs foram fornecidos pela UniPDS e **não são versionados** neste repositório (ver `.gitignore`).

---

## Construção da `abt_fraude`

Script: [`sql/tabela_unificada_modelo.sql`](sql/tabela_unificada_modelo.sql)

- **Tabelas que entram:** só as 4 no grão de transação. As duas dimensões não contribuem com nenhuma coluna do alvo.
- **JOIN:** `INNER JOIN` por `id_transacao`. As 4 tabelas têm exatamente 1 linha por transação (150.200 cada), então nenhuma linha se perde nem é duplicada.
- **Filtro `is_teste = 0` (150.200 → 150.000):** as 200 transações de teste não representam comportamento real de clientes e contaminariam o treino. A coluna não tem nulos (150.000 com 0, 200 com 1), então o filtro é seguro.
- **Colunas explícitas, sem `SELECT *`:** as 20 colunas estão na ordem exigida. Ficam de fora os metadados (`versao_api`, `canal_venda`, `experimento`, `moeda_calculo` etc.).

**Aceite:** 150.000 linhas × 20 colunas ✅

---

## Análises realizadas

Queries comentadas em [`sql/queries_analiticas.sql`](sql/queries_analiticas.sql).

1. **Tamanho do problema:** volume, taxa de fraude e valor exposto.
2. **Faixa de valor:** taxa de fraude (risco) e valor exposto (dinheiro), lado a lado.
3. **País:** taxa e participação no volume.
4. **Categoria:** o risco cadastrado em `dim_categorias` bate com a fraude real?
5. **Decis do score:** o modelo atual ordena o risco?
6. **Curva de captura:** quanto da fraude se pega revisando os X% de maior score?
7. **Tempo:** existe tendência ou sazonalidade?
8. **Ponto cego do modelo:** qual é o perfil da fraude que recebe score baixo?

**Convenções:**
- **Taxa de fraude = `100 × AVG(fraude)`.** Com uma classe rara, a contagem absoluta só favorece os segmentos maiores.
- **Piso de 1.000 transações por segmento:** evita que grupos pequenos liderem os rankings por puro ruído.
- **`LEFT JOIN` nas dimensões:** nenhuma transação some por falta de cadastro.

---

## Principais achados

- **O valor é o sinal mais forte, mas o risco não fica onde está o dinheiro.** A taxa sobe de 4,6% (até R$ 100) para 8,8% (R$ 100–500) e chega a **14,95% acima de R$ 500**, 3× a média. Só que essa faixa tem apenas 2% dos casos. A maior exposição está em **R$ 100–500: 42,6% do valor fraudado** (R$ 233 mil) com só 13,8% dos casos. → *Regra dura acima de R$ 500 e foco do modelo na faixa intermediária.*
- **O score atual funciona no topo.** O decil 10 tem **21,3%** de fraude (4× a média), e revisar os **30% de maior score captura 70,3%** da fraude. → *Usar o score como fila de prioridade.*
- **O modelo tem um ponto cego.** Os 3 decis de score mais baixo concentram **21,4% da fraude** (1.603 casos), mais que os 4 decis do meio juntos (8,3%). Essas fraudes não têm um perfil de país nem de ticket próprio, mas ainda têm ticket **1,6× maior** que as transações legítimas da mesma faixa. → *A regra de valor recupera parte do que o modelo perde, e a correção definitiva é recalibrar o modelo.*
- **O modelo exagera o risco da Argentina.** A Argentina é 21,5% do volume, mas **28% das transações legítimas de score alto**, com uma taxa real de fraude (3,69%) abaixo da média. Já o Brasil tem 5,52% de fraude e 75% do volume. → *Limiares por país.*
- **O cadastro de risco das categorias não discrimina fraude.** As categorias de risco "alto", "médio" e "baixo" têm 5,06%, 5,21% e 4,74% de fraude, todas praticamente na média. → *Revisar ou descartar esse campo como critério de risco.*

O período cobre março e abril de 2020, com taxas estáveis (5,04% e 4,96%). Não há sazonalidade a explorar.

---

## Recomendação

Montar a revisão manual em **duas camadas**:
1. Uma fila priorizada pelo score, cobrindo os 30% de maior risco (~70% da fraude).
2. Uma **regra dura por valor**, que pega o segmento mais arriscado (> R$ 500) e parte do ponto cego do modelo.

Em paralelo, abrir um **ciclo de recalibração do modelo** com foco em três pontos: as fraudes de score baixo, o excesso de alertas na Argentina e a faixa de R$ 100–500, onde está a maior perda em reais.

---

## Prints do relatório

<p align="center">
  <img src="assets/faixa.png" alt="Taxa de fraude por faixa de valor" width="48%" />
  <img src="assets/exposicao.png" alt="Participação no valor fraudado por faixa" width="48%" />
</p>
<p align="center">
  <img src="assets/decis.png" alt="Taxa de fraude por decil do score" width="48%" />
  <img src="assets/captura.png" alt="Curva de captura acumulada" width="48%" />
</p>
<p align="center">
  <img src="assets/pais.png" alt="Taxa de fraude por país" width="48%" />
  <img src="assets/categoria.png" alt="Taxa de fraude por risco cadastrado da categoria" width="48%" />
</p>

---

## Como reproduzir

**Pré-requisitos:** um projeto no Google BigQuery com as 6 tabelas carregadas num dataset, com os mesmos nomes dos arquivos. Nos scripts, troque `unipds-512411.Projeto_DeteccaoFraude` pelo seu `projeto.dataset`.

1. Rodar [`sql/tabela_unificada_modelo.sql`](sql/tabela_unificada_modelo.sql), que cria a `abt_fraude` e faz as checagens de aceite.
2. Rodar [`sql/queries_analiticas.sql`](sql/queries_analiticas.sql). Cada query gera um resultado separado.

**Nota de dialeto:** o código usa GoogleSQL. Para outros bancos, os ajustes principais são estes:
- **`IF()` e `COUNTIF()`:** trocar por `CASE WHEN` e `SUM(CASE WHEN ...)`.
- **`SAFE_DIVIDE`:** trocar por `NULLIF` no divisor.
- **`DATE_TRUNC`:** no PostgreSQL vira `DATE_TRUNC('month', data_compra)`; no SQLite, `strftime('%Y-%m', data_compra)`.

---

## Estrutura do repositório

```
projeto-sql-fraude/
├── README.md                          ← você está aqui
├── orientacao_e_gabarito/
│   └── orientacoes_do_case.docx       ← enunciado original do case
├── sql/
│   ├── tabela_unificada_modelo.sql    ← ETL: constrói a abt_fraude
│   └── queries_analiticas.sql         ← queries de todas as análises
├── relatorios/
│   ├── relatorio_fraude.md            ← relatório final (Markdown, versionado)
│   └── relatorio_fraude.pdf           ← mesmo relatório em PDF
├── apresentacao/
│   └── insights_fraude.pptx           ← deck executivo com os achados
└── assets/                            ← gráficos usados no relatório
    └── ticket · faixa · exposicao · decis · captura · pais · categoria (.png)
```

---

## Autor

**[Vitor Assunção Silva]** · [LinkedIn](https://www.linkedin.com/in/vitor-assuncao-silva/) · Novembro de 2026
Projeto da disciplina *SQL para Ciência de Dados*, UniPDS.
