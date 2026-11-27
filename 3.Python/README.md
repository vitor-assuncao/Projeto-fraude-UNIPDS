# Detecção de Fraude em Compras Online com Python

Análise exploratória de 150 mil compras online para entender o que diferencia uma compra fraudulenta de uma legítima.

> **Insight central:** quem não entrega nenhum documento tem **16% de fraude**, mais que o triplo da média. A madrugada e o Brasil também concentram fraudes, mas nenhum sinal isolado explica tudo: a fraude aparece na **combinação** de vários fatores.

---

## Contexto

Fraudes em compras online geram prejuízo direto para as lojas, com estornos e produtos perdidos. A loja já usa um modelo que dá um score de fraude para cada compra, mas ele ainda confunde muitas compras legítimas com fraudes.

Este projeto investiga os dados das compras para responder: **o que muda entre compras legítimas e fraudes?**

---

## Dados

Os dados foram fornecidos pela UniPDS, no capstone da disciplina *Python para Cientista de Dados*. São compras de março e abril de 2020, vindas de três sistemas diferentes:

| Arquivo | Formato | Conteúdo |
|---|---|---|
| `compras_marco.xlsx` | Excel | 76.961 compras de março |
| `compras_abril.csv` | CSV (padrão brasileiro: `;` e vírgula decimal) | 73.289 compras de abril |
| `documentos.json` | JSON | quais documentos cada comprador entregou |

- 150.000 compras, depois da remoção de 250 linhas duplicadas
- 5% das compras são fraude (base desbalanceada)

Depois da limpeza, os dados foram separados em duas bases, ligadas pela coluna `id_compra`:

| Base | Conteúdo |
|---|---|
| `dados_compras.csv` | data, hora, dia da semana, valor, país, produto, documentos entregues e a marcação de fraude |
| `fraudes_scores.csv` | os 10 scores de fraude, o score do modelo atual e a marcação de fraude |

Os arquivos de dados **não são versionados** neste repositório (ver `.gitignore`).

---

## Estrutura do projeto

```text
3.Python/
├── data/
│   ├── raw/                          # dados originais (não versionados)
│   └── processed/                    # dados unificados, limpos e separados
├── imagens/                          # gráficos usados neste README
├── notebooks/
│   ├── 1-carregamento.ipynb
│   ├── 2-limpeza.ipynb
│   ├── 3-analise_univariada.ipynb
│   └── 4-analise_bivariada.ipynb
├── pyproject.toml
└── uv.lock
```

---

## Etapas

### 1. Carregamento

Cada arquivo foi lido com a função do seu formato (`read_excel`, `read_csv` com `sep=";"` e `decimal=","`, e `read_json`). As colunas de documentos foram renomeadas para o padrão do projeto (`idCompra` → `id_compra`). Março e abril foram empilhados com `concat`, e os documentos foram juntados ao lado com `merge` pela coluna `id_compra`, gerando uma base única de 150.250 linhas e 21 colunas.

### 2. Limpeza e preparação

| Problema | Decisão |
|---|---|
| 250 linhas duplicadas (exportadas duas vezes) | removidas |
| Data lida como texto | convertida para data |
| País ausente em 194 compras | preenchido com "Desconhecido" |
| Scores com até 8,66% de ausentes | preenchidos com a mediana de cada score |
| Documento 2 ausente em 72,57% das compras | preenchido como não entregue |
| Documentos em formatos diferentes (`1`/`0` e `Y`/`N`) | padronizados para `1`/`0` |

Também foram criadas novas colunas: países agrupados (BR, AR e Outros), hora da compra e dia da semana.

### 3. Análise univariada

Distribuição de cada variável, uma por vez:

- O valor das compras é **assimétrico**: mediana de R$ 20 e média de R$ 43, puxada por poucas compras muito caras (máximo de R$ 3.696)
- Quase não há compras de madrugada: o movimento se concentra entre 9h e 21h
- 90% dos compradores entregam o documento 1, 55% o documento 3 e só 16% o documento 2

### 4. Análise bivariada

Comparação de cada variável entre compras legítimas e fraudes. Como a base é desbalanceada, a comparação usa **taxas de fraude** em cada grupo, e não contagens.

---

## Principais descobertas

**1. Quem não entrega nenhum documento frauda muito mais:** 16% de fraude, contra 4% de quem entrega algum.

![Taxa de fraude por entrega de documento](imagens/taxa_fraude_documento.png)

**2. O Brasil tem a maior taxa de fraude:** 5,5%, contra 3,7% da Argentina e 2,5% dos outros países.

![Taxa de fraude por país](imagens/taxa_fraude_pais.png)

**3. A madrugada concentra as fraudes:** 11% entre 0h e 5h, contra 5% no resto do dia. Em vários dias, a taxa passa de 15% nesse horário.

![Taxa de fraude por dia e hora](imagens/fraude_dia_hora.png)

**4. As fraudes custam um pouco mais**, com mediana de R$ 26 contra R$ 20, mas com bastante sobreposição entre as classes.

![Valor da compra por classe](imagens/valor_por_classe.png)

**5. Uma categoria de produto se destaca:** `cat_43b9c10` tem 16% de fraude, mais que o triplo da média.

**6. Nenhum score sozinho explica a fraude:** a maior correlação, a do score do modelo atual, é de apenas 0,17. A fraude aparece na combinação de vários sinais.

---

## Como executar

Pré-requisito: ter o [uv](https://docs.astral.sh/uv/) instalado.

```bash
git clone https://github.com/vitor-assuncao/Projeto-fraude-UNIPDS.git
cd Projeto-fraude-UNIPDS/3.Python
uv sync
```

O `uv sync` instala todas as bibliotecas nas versões usadas no projeto.

Depois, coloque os três arquivos originais (`compras_marco.xlsx`, `compras_abril.csv` e `documentos.json`) na pasta `data/raw/` e rode os notebooks da pasta `notebooks/` na ordem, do `1` ao `4`. Cada notebook lê os arquivos gerados pelo anterior.

---

## Próximos passos

- [ ] Treinar um modelo de classificação usando as variáveis mais promissoras (documentos, horário, país e categoria)
- [ ] Comparar o novo modelo com o score do modelo atual

---

## Tecnologias

Python, Pandas, NumPy, Matplotlib, Seaborn e uv.

---

## Autor

Vitor Assunção Silva · [LinkedIn] · [GitHub](https://github.com/vitor-assuncao)
