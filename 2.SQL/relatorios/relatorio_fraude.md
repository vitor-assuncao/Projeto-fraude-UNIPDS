# Detecção de Fraude em Transações

**Relatório de recomendações para a liderança de risco: onde está o problema e onde investir no próximo trimestre**

> Base analisada: `abt_fraude`, com 150.000 transações (1 linha por transação) e rótulo `fraude` (0/1).
> Métrica central: taxa de fraude = `100 × AVG(fraude)`. A prevalência global é de 5,0%.

---

## 1. Sumário executivo

A fraude é rara (5%), mas não é aleatória. Ela se concentra de forma previsível no **valor da compra** e no **topo do score do modelo atual**, o que permite atacar a maior parte da perda com uma fração do esforço de revisão. A análise também encontrou dois problemas que o time de risco provavelmente não conhece: o modelo tem um **ponto cego** e **exagera o risco da Argentina**.

| Achado | Leitura |
|---|---|
| **O valor é o sinal mais forte** | Acima de R$ 500, a taxa é de 14,95%, 3× a média e com a maior perda por caso. |
| **Risco ≠ dinheiro** | A maior exposição em reais está na faixa de R$ 100–500 (42,6% do valor fraudado), não na faixa mais arriscada. |
| **O score funciona no topo** | Revisar os 30% de maior score captura 70,3% da fraude. |
| **O score tem um ponto cego** | Os 3 decis de score mais baixo concentram 21,4% da fraude, mais que os 4 decis do meio juntos. |
| **O score exagera o risco da Argentina** | A Argentina tem 28% das transações legítimas de score alto, mas fraude abaixo da média. |
| **O cadastro de categoria não ajuda** | Os níveis de risco "alto", "médio" e "baixo" têm praticamente a mesma taxa de fraude. |

**Recomendação central:** montar uma revisão em **duas camadas**, com uma fila pelo score e uma regra dura por valor, e abrir um **ciclo de recalibração do modelo** focado no ponto cego, na Argentina e na faixa de R$ 100–500.

---

## 2. Contexto e método

O time de risco precisa decidir onde investir: apertar regras, treinar um novo modelo ou colocar revisão manual em algum segmento. A análise parte da `abt_fraude`, que junta a transação e os três blocos de score, já sem as 200 transações de teste. As dimensões `dim_paises` e `dim_categorias` dão nome e contexto aos segmentos.

**Escolhas de método:**
- **Taxa, não contagem.** Com 5% de prevalência, a contagem absoluta só reflete o tamanho do segmento. A exceção deliberada é a exposição financeira, em que o valor absoluto em reais é justamente o que interessa. Por isso, taxa e reais aparecem lado a lado.
- **Piso de 1.000 transações.** Segmentos menores ficam de fora dos rankings, porque um país com 12 compras e 1 fraude "lideraria" sem significar nada.
- **O modelo avaliado por faixas, não por uma métrica única.** A base é fatiada em decis de score para checar se a taxa cresce de forma consistente.
- **Qualidade dos dados checada.** Não há `valor_compra` nulo, e todas as transações têm país e categoria cadastrados nas dimensões.

As queries estão em [`sql/queries_analiticas.sql`](../sql/queries_analiticas.sql), numeradas conforme as seções abaixo.

---

## 3. Tamanho do problema *(query 1)*

| Transações | Fraudes | Taxa de fraude | Valor exposto |
|:---:|:---:|:---:|:---:|
| 150.000 | 7.500 | 5,0% | R$ 547 mil |

![Ticket médio: geral vs. fraude](../assets/ticket.png)

O ticket médio de uma fraude (R$ 72,97) é **1,7×** o ticket médio geral (R$ 43,52). A fraude busca transações de maior valor, o que já antecipa o principal sinal de risco.

---

## 4. Valor da compra: onde está o risco e onde está o dinheiro *(query 2)*

![Taxa de fraude por faixa de valor](../assets/faixa.png)

O risco cresce de forma limpa com o ticket: **4,6%** até R$ 100, **8,8%** entre R$ 100 e 500 e **14,95%** acima de R$ 500. Olhar só a taxa, porém, é enganoso quando o objetivo é evitar perda em reais:

| Faixa | Transações | Taxa | % dos casos | Valor exposto | % do valor | Perda média / fraude |
|---|---:|---:|---:|---:|---:|---:|
| até R$ 100 | 137.284 | 4,60% | 84,2% | R$ 169,6 mil | 31,0% | R$ 26,87 |
| R$ 100–500 | 11.679 | 8,84% | 13,8% | R$ 233,4 mil | **42,6%** | R$ 226,15 |
| acima de R$ 500 | 1.037 | **14,95%** | 2,1% | R$ 144,3 mil | 26,4% | **R$ 930,68** |

![Participação no valor fraudado por faixa](../assets/exposicao.png)

**Três leituras práticas:**
- **Acima de R$ 500: revisão obrigatória.** É a maior taxa e a maior perda por caso, com só ~1.000 transações. O custo de revisar é baixo e o retorno, alto.
- **R$ 100–500: onde o modelo tem mais alavancagem.** A faixa concentra a maior fatia do dinheiro, mas o volume (~11.700) é grande demais para revisar tudo à mão. É aqui que um score melhor mais reduz perda em reais.
- **Até R$ 100: automação, não revisão.** Ela tem 84% dos casos, mas a perda média é de só R$ 27, o que não justifica revisão manual.

---

## 5. O modelo atual ordena o risco? *(queries 5 e 6)*

![Taxa de fraude por decil do score](../assets/decis.png)

O topo funciona. O **decil 10 tem 21,3% de fraude**, cerca de 4× a média, e os decis 8 e 9 também ficam acima dela. Mas a ordem quebra embaixo: os **decis 1 a 3 (scores mais baixos) têm mais fraude que os decis 4 a 7**. O decil 2 (4,6%) tem 15× a taxa do decil 4 (0,3%).

![Curva de captura acumulada](../assets/captura.png)

Na prática, isso aparece na curva de captura:

| % da fila revisada (maior score primeiro) | 10% | 20% | 30% | 50% | 70% | 100% |
|---|---:|---:|---:|---:|---:|---:|
| % da fraude capturada | 42,8% | 59,9% | **70,3%** | 76,8% | 78,6% | 100% |

- **O começo da curva é excelente:** revisar um terço da fila pega 70% da fraude.
- **Entre 30% e 70% da fila, a curva quase para.** Revisar mais 40% da base acrescenta só 8 pontos.
- **Os últimos 30%, os scores mais baixos, ainda guardam 21,4% de toda a fraude** (1.603 casos).

**Conclusão:** o score é ótimo como **fila de prioridade**, mas não pode ser usado como corte único. Qualquer limiar abaixo do qual "não se revisa" deixa passar uma em cada cinco fraudes.

---

## 6. Quem é a fraude que o modelo não vê? *(query 8)*

Para entender o ponto cego, comparamos o perfil das fraudes e das transações legítimas em cada faixa de score:

| Faixa de score | Classe | Transações | Ticket médio | % acima de R$ 100 | % Brasil | % Argentina |
|---|---|---:|---:|---:|---:|---:|
| baixo (decis 1–3) | legítima | 42.637 | R$ 37,19 | 6,6% | 76,2% | 19,3% |
| baixo (decis 1–3) | **fraude** | 1.603 | **R$ 58,53** | **10,9%** | 77,7% | 20,0% |
| meio (decis 4–7) | legítima | 59.490 | R$ 37,42 | 6,6% | 76,6% | 18,8% |
| meio (decis 4–7) | fraude | 598 | R$ 57,97 | 12,4% | 81,3% | 16,7% |
| alto (decis 8–10) | legítima | 40.373 | R$ 53,73 | 11,9% | 67,8% | **28,1%** |
| alto (decis 8–10) | fraude | 5.299 | R$ 79,03 | 17,7% | 83,6% | 14,3% |

**Três conclusões:**
1. **O ponto cego não tem um perfil simples.** As fraudes de score baixo têm o mesmo ticket e o mesmo mix de países que as de score médio. Não é *card testing* (o ticket não é menor) nem um país específico. A causa está nas features do modelo, e a solução é recalibrar, não criar uma regra pontual.
2. **O sinal de valor continua funcionando dentro do ponto cego.** Mesmo com score baixo, a fraude tem ticket 1,6× maior que a transação legítima. Uma regra por valor recupera parte do que o modelo perde, e é por isso que as duas camadas se complementam.
3. **O modelo exagera o risco da Argentina.** A Argentina é 21,5% do volume, mas 28,1% das transações *legítimas* de score alto, enquanto representa só 14,3% das *fraudes* de score alto. Isso gera falsos positivos: revisão desperdiçada e atrito com clientes bons.

---

## 7. País *(query 3)*

![Taxa de fraude por país](../assets/pais.png)

| País | Transações | % do volume | Taxa de fraude |
|---|---:|---:|---:|
| Brasil | 111.628 | 75,0% | **5,52%** |
| Argentina | 31.964 | 21,5% | 3,69% |
| Estados Unidos | 2.273 | 1,5% | 3,08% |
| Uruguai | 2.967 | 2,0% | 0,98% |

O **Brasil é o único país acima da média** e domina o volume, então domina também a taxa consolidada. Somado ao viés do modelo contra a Argentina (seção 6), isso pede **limiares calibrados por país**, em vez do mesmo rigor para todos os mercados.

---

## 8. Categoria de produto *(query 4)*

![Taxa de fraude por risco cadastrado](../assets/categoria.png)

| Risco cadastrado | Transações | Taxa de fraude |
|---|---:|---:|
| baixo | 49.542 | 4,74% |
| médio | 47.079 | 5,21% |
| alto | 53.379 | 5,06% |

O campo `nivel_risco_categoria` **não discrimina fraude**: categorias "alto risco" fraudam menos que as de "médio". No nível de departamento, a variação também é pequena, de 4,3% (Beleza & Saúde) a 6,1% (Automotivo). Hoje, qualquer regra baseada nesse cadastro gera atrito sem reduzir fraude.

---

## 9. Comportamento no tempo *(query 7)*

A base cobre março (5,04%) e abril de 2020 (4,96%). As taxas são praticamente iguais e não há tendência nem sazonalidade. Dois meses são um período curto demais para sustentar qualquer leitura temporal, e isso também é uma conclusão.

---

## 10. Recomendações priorizadas

1. **Fila de revisão pelo score.** Ordenar a revisão manual pelo score e concentrar o esforço nos 30% de maior risco, o que cobre ~70% da fraude com um terço da fila. *Impacto imediato, custo zero de desenvolvimento.*
2. **Regra dura por valor.** Revisão obrigatória acima de R$ 500 (14,95% de fraude, ~R$ 931 por caso, só ~1.000 transações). Essa regra também recupera parte das fraudes que o modelo pontua baixo. *Simples de implementar.*
3. **Recalibrar o modelo, com três focos:**
   - **o ponto cego,** com 21% da fraude em score baixo;
   - **a Argentina,** com excesso de falsos positivos;
   - **a faixa de R$ 100–500,** que tem a maior perda em reais.

   É o item de **maior alavancagem no médio prazo**, porque melhora toda a fila.
4. **Limiares por país.** O Brasil concentra risco e volume, e a Argentina e o Uruguai pedem menos rigor do que recebem hoje.
5. **Revisar o cadastro de risco das categorias.** Na forma atual, ele não deve ser usado como critério de bloqueio ou revisão.

**Limitação:** taxa de fraude não é o mesmo que limiar de decisão. A escolha de onde cortar depende do custo relativo entre bloquear um cliente bom (falso positivo) e deixar passar uma fraude (falso negativo). O próximo passo natural é simular limiares contra esses custos.

---

## Apêndice: resumo numérico

| Análise | Resultado |
|---|---|
| Panorama | 150.000 transações · 7.500 fraudes · 5,0% · R$ 547.271,12 expostos |
| Ticket médio | Fraude R$ 72,97 vs. geral R$ 43,52 (1,7×) |
| Faixa de valor (taxa) | ≤100: 4,60% · 100–500: 8,84% · >500: 14,95% |
| Faixa de valor (exposição) | ≤100: 31,0% · 100–500: 42,6% · >500: 26,4% |
| Decis do score | 1: 2,78 · 2: 4,59 · 3: 3,32 · 4: 0,29 · 5: 0,61 · 6: 1,31 · 7: 1,94 · 8: 5,23 · 9: 8,64 · 10: 21,29 (%) |
| Captura acumulada | 10% → 42,8% · 30% → 70,3% · 50% → 76,8% · 70% → 78,6% |
| País (≥ 1.000) | BR 5,52% · AR 3,69% · US 3,08% · UY 0,98% |
| Risco cadastrado | baixo 4,74% · médio 5,21% · alto 5,06% |
| Tempo | 2020-03: 5,04% · 2020-04: 4,96% |
