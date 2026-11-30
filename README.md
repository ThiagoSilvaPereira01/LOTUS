# Lotus — Controle Financeiro Pessoal

Aplicativo de controle financeiro pessoal **100% manual e privado** (sem Open Finance, sem integração bancária e sem leitura de SMS), construído em **Flutter** com foco em agilidade e visual **Dark Mode**.

## Identidade Visual (Dark Mode)

| Papel | Cor | Hex |
|---|---|---|
| Primary Background | Preto profundo | `#0A0A0A` |
| Secondary Background | Cinza chumbo | `#141414` |
| Primary Color | Vermelho carmesim | `#E50914` |
| Secondary Color (Receitas) | Verde esmeralda | `#10B981` |
| Primary Text | Branco | `#FFFFFF` |
| Secondary Text | Cinza claro | `#A3A3A3` |

## Funcionalidades

- **Tela Inicial (`HomePage`):** Card de Saldo Atual com modo privacidade (ícone de olho persistido), resumo mensal (Entradas vs. Saídas), gráfico de rosca por categoria, gráfico de evolução dos últimos 6 meses e últimas 5 transações.
- **Lançamento Rápido em 3 Toques (`AddTransactionBottomSheet`):** Bottom Sheet com foco automático no valor, categorias rápidas, formas de pagamento (`Pix`, `Crédito`, `Débito`, `Dinheiro`), data automática e **parcelamento automático no Crédito (`2x` a `24x`)** com divisão exata em centavos.
- **Edição e Exclusão Inteligente:** Toque em qualquer lançamento para editar; em compras parceladas, escolha excluir apenas 1 parcela ou toda a série.
- **Extrato (`TransactionsPage`):** Filtros por mês, busca instantânea, tipo, categoria, swipe para excluir e **exportação CSV** compatível com Excel brasileiro (`;` + UTF-8 BOM).
- **Limites (`BudgetsPage`):** Orçamento mensal por categoria com `ProgressBar` que muda para carmesim ao atingir ≥ 90% ou estourar o limite.
- **Contas Fixas em 1 Toque (`RecurringBillsSheet`):** Detecta lançamentos recorrentes pendentes no mês e aplica todos de uma vez sem duplicar.
- **Arquitetura Pronta para Firebase:** Persistência local via `SharedPreferences` + repositório `FirestoreLotusRepository` estruturado para `users/{uid}/categories` e `users/{uid}/transactions`.

## Como rodar

```bash
flutter pub get
flutter test
flutter run -d chrome
```
