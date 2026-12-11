const { onRequest } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const admin = require('firebase-admin');

if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();
const PLUGGY_BASE = 'https://api.pluggy.ai';

const pluggyClientId = defineSecret('PLUGGY_CLIENT_ID');
const pluggyClientSecret = defineSecret('PLUGGY_CLIENT_SECRET');

function normalizeText(value) {
  return String(value || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .trim();
}

/**
 * Safely converts Firestore Timestamp, Date, ISO string, or epoch ms to a JS Date.
 * Fixes the bug where `new Date(firestoreTimestamp)` produced Invalid Date and
 * prevented stale Open Finance transactions from ever being pruned.
 */
function parseFirestoreDate(raw) {
  if (!raw) return null;
  if (raw instanceof Date) {
    return Number.isNaN(raw.getTime()) ? null : raw;
  }
  if (typeof raw.toDate === 'function') {
    const d = raw.toDate();
    return d instanceof Date && !Number.isNaN(d.getTime()) ? d : null;
  }
  if (typeof raw === 'object') {
    const secs = raw._seconds ?? raw.seconds;
    if (typeof secs === 'number') {
      return new Date(secs * 1000);
    }
  }
  if (typeof raw === 'string' || typeof raw === 'number') {
    const d = new Date(raw);
    return Number.isNaN(d.getTime()) ? null : d;
  }
  return null;
}

const KNOWN_INSTITUTIONS = [
  { match: ['bradesco', 'bradescard'], label: 'Banco Bradesco' },
  { match: ['nubank', 'nu pagamentos', 'nuconta', 'ultravioleta'], label: 'Nubank' },
  { match: ['banco inter', 'inter s.a', 'intermedium', 'inter'], label: 'Banco Inter' },
  { match: ['itau', 'itaucard', 'uniclass', 'personnalite'], label: 'Itaú' },
  { match: ['mercado pago', 'mercadopago'], label: 'Mercado Pago' },
  { match: ['santander', 'way santander'], label: 'Santander' },
  { match: ['banco do brasil', 'ourocard'], label: 'Banco do Brasil' },
  { match: ['caixa economica', 'caixa tem', 'caixa'], label: 'Caixa' },
  { match: ['c6 bank', 'c6bank', 'c6'], label: 'C6 Bank' },
  { match: ['btg pactual', 'btg'], label: 'BTG Pactual' },
  { match: ['xp investimentos', 'cartao xp', 'banco xp'], label: 'XP' },
  { match: ['sicredi'], label: 'Sicredi' },
  { match: ['sicoob'], label: 'Sicoob' },
  { match: ['picpay'], label: 'PicPay' },
  { match: ['pagbank', 'pagseguro'], label: 'PagBank' },
  { match: ['neon'], label: 'Neon' },
  { match: ['will bank', 'willbank'], label: 'Will Bank' },
  { match: ['safra'], label: 'Safra' },
  { match: ['banco pan', 'pan'], label: 'Banco Pan' },
  { match: ['banrisul'], label: 'Banrisul' },
  { match: ['original'], label: 'Banco Original' },
  { match: ['rico'], label: 'Rico' },
];

function isAggregatorConnector(name) {
  const n = normalizeText(name);
  return !n || n.includes('meupluggy') || n.includes('meu pluggy');
}

function matchInstitutionFromText(text) {
  const norm = normalizeText(text);
  if (!norm) return null;
  for (const inst of KNOWN_INSTITUTIONS) {
    if (inst.match.some((kw) => norm.includes(kw))) {
      return inst.label;
    }
  }
  return null;
}

/**
 * Resolves the real Brazilian bank name even when synced via the MeuPluggy aggregator,
 * inspecting account name, marketingName, owner, and sibling accounts in the same item.
 */
function inferInstitutionName(acc, connectorName, fallbackInstitution = null) {
  if (!isAggregatorConnector(connectorName)) {
    return connectorName;
  }
  const candidates = [
    acc?.marketingName,
    acc?.name,
    acc?.bankData?.institution,
    acc?.creditData?.brand,
  ];
  for (const cand of candidates) {
    const matched = matchInstitutionFromText(cand);
    if (matched) return matched;
  }
  if (fallbackInstitution && !isAggregatorConnector(fallbackInstitution)) {
    return fallbackInstitution;
  }
  const rawName = String(acc?.name || '').trim();
  if (
    rawName &&
    !['visa', 'mastercard', 'elo', 'amex', 'cartao', 'conta corrente', 'poupanca'].some(
      (generic) => normalizeText(rawName).startsWith(generic)
    )
  ) {
    return rawName;
  }
  return connectorName || 'Banco Open Finance';
}

/**
 * Distinguishes credit card bill payments (noise: already represented by the card's
 * purchases) from genuine card refunds/cashback/credits (which MUST be kept to reduce
 * the bill total accurately!).
 */
function isCreditCardBillPaymentEntry(tx) {
  const cat = normalizeText(tx.category);
  const desc = normalizeText(tx.description || tx.descriptionRaw);
  const isRefund =
    desc.includes('estorno') ||
    desc.includes('reembolso') ||
    desc.includes('refund') ||
    desc.includes('cashback') ||
    desc.includes('devolucao') ||
    desc.includes('chargeback') ||
    desc.includes('desconto') ||
    desc.includes('bonificacao') ||
    desc.includes('credito iof');
  if (isRefund) return false;

  return (
    cat.includes('credit card payment') ||
    cat === 'payment' ||
    desc.includes('pagto') ||
    desc.includes('pgto') ||
    desc.includes('pagamento') ||
    desc.includes('pag boleto') ||
    desc.includes('pag fatura') ||
    desc.includes('payment received') ||
    desc.includes('deb aut') ||
    desc.includes('debito automatico') ||
    desc.includes('inclusao de pagamento') ||
    desc.includes('credito de pagamento') ||
    desc.includes('fatura paga') ||
    desc.includes('recebimento de fatura')
  );
}

/**
 * Filters out Open Finance noise that distorts personal Receitas / Despesas:
 * - Credit card bill payments (keeps refunds/estornos/cashback so bill totals match!)
 * - Automatic investment sweeps (e.g., Bradesco Invest Fácil auto-apply/redeem)
 * - Same-person internal transfers
 * - Checking-account credit card bill payments when a credit card is also connected
 */
function getExclusionReason(tx, isCredit, hasAnyCreditCard) {
  const rawType = String(tx.type || '').toUpperCase();
  const cat = normalizeText(tx.category);
  const desc = normalizeText(tx.description || tx.descriptionRaw);

  if (isCredit) {
    if (rawType === 'CREDIT') {
      if (isCreditCardBillPaymentEntry(tx)) {
        return 'credit_card_bill_payment';
      }
      // Keep refunds/estornos/cashback so credit card bill totals are exact!
      return null;
    }
    return null;
  }

  // Bank account: automatic investment sweeps (Invest Fácil, Rende Fácil, CDB, Poupança auto)
  const isInvestmentSweep =
    cat.includes('investment') ||
    cat.includes('investimento') ||
    desc.includes('invest facil') ||
    desc.includes('investf') ||
    desc.includes('aplic.invest') ||
    desc.includes('resg.invest') ||
    desc.includes('aplicacao autom') ||
    desc.includes('resgate autom') ||
    desc.includes('apl autom') ||
    desc.includes('resg autom') ||
    desc.includes('aplicacao financ') ||
    desc.includes('resgate financ') ||
    desc.includes('rende facil') ||
    desc.includes('aplicacao cdb') ||
    desc.includes('resgate cdb') ||
    desc.includes('aplic poupanca') ||
    desc.includes('resg poupanca') ||
    desc.includes('resgate invest') ||
    desc.includes('aplicacao invest');
  if (isInvestmentSweep) {
    return 'investment_sweep';
  }

  // Bank account: same-person transfers
  const isSamePerson =
    cat.includes('same person') ||
    cat.includes('mesma titularidade') ||
    desc.includes('mesma titularidade') ||
    desc.includes('transf entre contas') ||
    desc.includes('transf.entre contas') ||
    desc.includes('entre contas proprias') ||
    desc.includes('transferencia propria');
  if (isSamePerson) {
    return 'same_person_transfer';
  }

  // Bank account: credit card bill payment (prevents double-counting card purchases)
  if (hasAnyCreditCard) {
    const isCardBillPayment =
      cat.includes('credit card payment') ||
      desc.includes('pagto cartao') ||
      desc.includes('pgto cartao') ||
      desc.includes('pagamento cartao') ||
      desc.includes('pagamento de cartao') ||
      desc.includes('pagto eletronico cartao') ||
      desc.includes('fatura cartao') ||
      desc.includes('pagamento fatura') ||
      desc.includes('pagamento de fatura') ||
      desc.includes('pag fatura') ||
      desc.includes('pagto fatura') ||
      desc.includes('pgto fatura') ||
      desc.includes('bradescard') ||
      desc.includes('cartao de credito') ||
      desc.includes('cartao credito') ||
      desc.includes('visa platinum') ||
      desc.includes('deb aut cartao') ||
      desc.includes('debito automatico cartao') ||
      desc.includes('itaucard') ||
      desc.includes('nubank fatura') ||
      desc.includes('fatura nubank') ||
      desc.includes('fatura inter') ||
      desc.includes('fatura visa') ||
      desc.includes('fatura mastercard');
    if (isCardBillPayment) {
      return 'bank_card_bill_payment';
    }
  }

  return null;
}

async function verifyUser(req) {
  const authHeader = req.headers.authorization || '';
  if (!authHeader.startsWith('Bearer ')) {
    const err = new Error('Missing Firebase Authorization Bearer token.');
    err.status = 401;
    throw err;
  }
  const idToken = authHeader.slice(7).trim();
  const decoded = await admin.auth().verifyIdToken(idToken);
  return decoded.uid;
}

async function getPluggyApiKey() {
  const clientId = pluggyClientId.value().trim();
  const clientSecret = pluggyClientSecret.value().trim();

  const res = await fetch(`${PLUGGY_BASE}/auth`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
    body: JSON.stringify({ clientId, clientSecret }),
  });

  if (!res.ok) {
    const text = await res.text();
    throw new Error(`Pluggy /auth failed (${res.status}): ${text}`);
  }
  const data = await res.json();
  return data.apiKey;
}

/**
 * Discovers any additional Pluggy items created for this Firebase user
 * (e.g. via Pluggy Connect or MeuPluggy), ignoring 404/403 if the API plan
 * restricts global /items listing.
 */
async function discoverUserItems(apiKey, uid) {
  const headers = { 'X-API-KEY': apiKey, Accept: 'application/json' };
  const endpoints = [
    `${PLUGGY_BASE}/items?clientUserId=${encodeURIComponent(uid)}`,
    `${PLUGGY_BASE}/v2/items?clientUserId=${encodeURIComponent(uid)}`,
  ];
  for (const url of endpoints) {
    try {
      const res = await fetch(url, { headers });
      if (!res.ok) continue;
      const data = await res.json();
      const results = Array.isArray(data) ? data : data.results || [];
      if (results.length > 0) {
        return results
          .filter((item) => {
            if (!item || !item.id) return false;
            if (item.clientUserId && item.clientUserId !== uid) return false;
            return true;
          })
          .map((item) => String(item.id).trim())
          .filter(Boolean);
      }
    } catch (_) {
      // Ignore discovery failures; fall back to stored itemIds
    }
  }
  return [];
}

/**
 * Fetches transactions for an account using Pluggy v2 cursor pagination
 * (up to `maxPages`) and, for credit cards, supplements recent bills via
 * `GET /bills/{billId}/transactions` if any bill has missing entries.
 */
async function fetchAccountTransactions(acc, { headers, fromDate, billsForAcc, maxPages = 10 }) {
  const results = [];
  const seenLocal = new Set();

  let nextUrl = `${PLUGGY_BASE}/v2/transactions?accountId=${encodeURIComponent(acc.id)}&dateFrom=${fromDate}`;
  for (let page = 0; page < maxPages && nextUrl; page++) {
    const txRes = await fetch(nextUrl, { headers });
    if (!txRes.ok) {
      const errText = await txRes.text();
      console.log(
        '[pluggySync] /v2/transactions error',
        acc.id,
        txRes.status,
        errText.slice(0, 200)
      );
      break;
    }
    const txData = await txRes.json();
    for (const tx of txData.results || []) {
      if (!tx || !tx.id || seenLocal.has(tx.id)) continue;
      seenLocal.add(tx.id);
      results.push(tx);
    }

    const nextQuery = txData.next;
    if (typeof nextQuery === 'string' && nextQuery.length > 0) {
      nextUrl = nextQuery.startsWith('http')
        ? nextQuery
        : `${PLUGGY_BASE}/v2/transactions${nextQuery.startsWith('?') ? nextQuery : `?${nextQuery}`}`;
    } else {
      nextUrl = null;
    }
  }

  // Supplement the 4 most recent credit card bills via /bills/{billId}/transactions
  // so closed/current bills are never missing older installment postings.
  if (Array.isArray(billsForAcc) && billsForAcc.length > 0) {
    const recentBills = billsForAcc
      .slice()
      .sort((a, b) => String(b.dueDate || '').localeCompare(String(a.dueDate || '')))
      .slice(0, 4);

    for (const bill of recentBills) {
      if (!bill || !bill.id) continue;
      try {
        const billTxRes = await fetch(
          `${PLUGGY_BASE}/bills/${encodeURIComponent(bill.id)}/transactions?pageSize=500`,
          { headers }
        );
        if (!billTxRes.ok) continue;
        const billTxData = await billTxRes.json();
        const billTxs = Array.isArray(billTxData)
          ? billTxData
          : billTxData.results || [];
        for (const tx of billTxs) {
          if (!tx || !tx.id) continue;
          if (seenLocal.has(tx.id)) {
            // Backfill pluggyBillId on existing tx if missing
            const existing = results.find((r) => r.id === tx.id);
            if (existing && !existing.creditCardMetadata?.billId && !existing.pluggyBillId) {
              existing.pluggyBillId = bill.id;
            }
            continue;
          }
          seenLocal.add(tx.id);
          results.push({ ...tx, pluggyBillId: bill.id });
        }
      } catch (_) {
        // Endpoint optional per connector
      }
    }
  }

  return results;
}

/**
 * POST /pluggyConnectToken
 * Generates a short-lived Pluggy Connect Token for the authenticated Firebase user.
 * Supports both adding a new bank and reconnecting/updating an existing `itemId`.
 */
exports.pluggyConnectToken = onRequest(
  {
    region: 'southamerica-east1',
    cors: true,
    secrets: [pluggyClientId, pluggyClientSecret],
  },
  async (req, res) => {
    try {
      if (req.method !== 'POST') {
        return res.status(405).json({ error: 'Method not allowed' });
      }
      const uid = await verifyUser(req);
      const apiKey = await getPluggyApiKey();

      const body = req.body || {};
      const options = {
        clientUserId: uid,
        ...(body.webhookUrl ? { webhookUrl: body.webhookUrl } : {}),
        ...(body.oauthRedirectUri ? { oauthRedirectUri: body.oauthRedirectUri } : {}),
        ...(typeof body.avoidDuplicates === 'boolean'
          ? { avoidDuplicates: body.avoidDuplicates }
          : { avoidDuplicates: false }),
      };

      const payload = {
        options,
        ...(body.itemId ? { itemId: String(body.itemId).trim() } : {}),
      };

      const pluggyRes = await fetch(`${PLUGGY_BASE}/connect_token`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Accept: 'application/json',
          'X-API-KEY': apiKey,
        },
        body: JSON.stringify(payload),
      });

      const data = await pluggyRes.json();
      if (!pluggyRes.ok) {
        return res.status(pluggyRes.status).json(data);
      }

      return res.status(200).json({ accessToken: data.accessToken });
    } catch (err) {
      return res
        .status(err.status || 500)
        .json({ error: err.message || 'Internal error' });
    }
  }
);

/**
 * POST /pluggySync
 * Registers a newly connected itemId (if provided), auto-discovers user items,
 * deduplicates accounts, infers real Brazilian bank names even under MeuPluggy,
 * fetches complete bills + investments + filtered transactions (keeping card refunds),
 * fixes Firestore Timestamp pruning, and returns full diagnostics.
 */
exports.pluggySync = onRequest(
  {
    region: 'southamerica-east1',
    cors: true,
    secrets: [pluggyClientId, pluggyClientSecret],
  },
  async (req, res) => {
    try {
      if (req.method !== 'POST') {
        return res.status(405).json({ error: 'Method not allowed' });
      }
      const uid = await verifyUser(req);
      const body = req.body || {};
      const daysBack = Math.min(Math.max(Number(body.daysBack || 180), 30), 365);

      const userRef = db.collection('users').doc(uid);
      const cfgRef = userRef.collection('open_finance').doc('config');
      const cfgSnap = await cfgRef.get();
      const storedItemIds = Array.isArray(cfgSnap.data()?.itemIds)
        ? cfgSnap.data().itemIds
        : [];

      const incomingIds = Array.isArray(body.itemIds) ? [...body.itemIds] : [];
      if (body.itemId && typeof body.itemId === 'string') {
        incomingIds.push(body.itemId);
      }

      const apiKey = await getPluggyApiKey();
      const headers = { 'X-API-KEY': apiKey, Accept: 'application/json' };

      // Auto-discover any additional items belonging to this Firebase user
      const discoveredIds = await discoverUserItems(apiKey, uid);

      // Process newest incoming items first so fresh items win deduplication
      const itemIds = Array.from(
        new Set(
          [...incomingIds, ...discoveredIds, ...storedItemIds.slice().reverse()]
            .map((v) => String(v || '').trim())
            .filter(Boolean)
        )
      );

      if (itemIds.length === 0) {
        return res.status(200).json({
          items: [],
          accounts: [],
          bills: [],
          transactions: [],
          investments: [],
          warnings: ['Nenhum banco conectado ainda.'],
          diagnostics: {
            daysBack,
            prunedItems: 0,
            prunedFirestoreTx: 0,
            filteredStats: {},
          },
        });
      }

      const fromDateObj = new Date(Date.now() - daysBack * 86400 * 1000);
      const fromDate = fromDateObj.toISOString().slice(0, 10);

      const items = [];
      const activeItemIds = [];
      const accounts = [];
      const investments = [];
      const seenAccountIds = new Set();
      const seenBillIds = new Set();
      const seenTxIds = new Set();
      const bills = [];
      const rawAccountEntries = [];
      const warnings = [];

      // Pass 1: fetch items, accounts (with inferred real bank names), and investments
      for (const itemId of itemIds) {
        let itemInfo = null;
        const itemRes = await fetch(`${PLUGGY_BASE}/items/${encodeURIComponent(itemId)}`, {
          headers,
        });
        if (itemRes.ok) {
          const itemJson = await itemRes.json();
          itemInfo = {
            id: itemJson.id || itemId,
            connectorName: itemJson.connector?.name || 'Banco Open Finance',
            institutionName: itemJson.connector?.name || 'Banco Open Finance',
            status: itemJson.status || 'UPDATED',
            executionStatus: itemJson.executionStatus || null,
            errorMessage: itemJson.error?.message || null,
            products: itemJson.connector?.products || [],
            lastUpdatedAt: itemJson.lastUpdatedAt || null,
            accountCount: 0,
            cardCount: 0,
          };
          console.log('[pluggySync] item', {
            itemId,
            connector: itemInfo.connectorName,
            status: itemInfo.status,
            executionStatus: itemInfo.executionStatus,
          });
        } else {
          warnings.push(`Falha ao ler conexão ${itemId} (HTTP ${itemRes.status})`);
          continue;
        }

        const accRes = await fetch(
          `${PLUGGY_BASE}/accounts?itemId=${encodeURIComponent(itemId)}`,
          { headers }
        );
        if (!accRes.ok) {
          warnings.push(
            `Falha ao listar contas de ${itemInfo.connectorName} (HTTP ${accRes.status})`
          );
          // Keep item in UI if it needs user reconnection instead of hiding it silently
          if (itemInfo.status === 'LOGIN_ERROR' || itemInfo.status === 'WAITING_USER_INPUT') {
            items.push(itemInfo);
            activeItemIds.push(itemId);
          }
          continue;
        }
        const accData = await accRes.json();
        const itemAccounts = accData.results || [];

        // Find dominant bank name in this item (helps name generic cards like "VISA PLATINUM")
        let siblingInstitution = null;
        for (const a of itemAccounts) {
          const matched = matchInstitutionFromText(a?.marketingName || a?.name);
          if (matched) {
            siblingInstitution = matched;
            break;
          }
        }

        // Fetch investments for this item (captures Bradesco Invest Fácil / CDB / Renda Fixa)
        let itemInvestmentBalance = 0;
        try {
          const invRes = await fetch(
            `${PLUGGY_BASE}/investments?itemId=${encodeURIComponent(itemId)}`,
            { headers }
          );
          if (invRes.ok) {
            const invData = await invRes.json();
            for (const inv of invData.results || []) {
              if (!inv || !inv.id) continue;
              const bal = Number(inv.balance || inv.amount || 0);
              itemInvestmentBalance += bal;
              investments.push({
                id: inv.id,
                itemId,
                name: inv.name || 'Investimento',
                type: inv.type || 'FIXED_INCOME',
                subtype: inv.subtype || null,
                balance: bal,
                institutionName:
                  matchInstitutionFromText(inv.institution?.name || inv.name) ||
                  siblingInstitution ||
                  itemInfo.connectorName,
              });
            }
          }
        } catch (_) {
          // Investments product may not be enabled for all items
        }

        const resolvedInstitutions = new Set();
        let contributedUniqueAccount = false;

        for (const acc of itemAccounts) {
          if (!acc || !acc.id || seenAccountIds.has(acc.id)) continue;
          seenAccountIds.add(acc.id);
          contributedUniqueAccount = true;

          const realInstitution = inferInstitutionName(
            acc,
            itemInfo.connectorName,
            siblingInstitution
          );
          resolvedInstitutions.add(realInstitution);

          const accType = String(acc.type || '').toUpperCase();
          const accSub = String(acc.subtype || '').toUpperCase();
          const isCredit = accType === 'CREDIT' || accSub.includes('CREDIT');
          if (isCredit) {
            itemInfo.cardCount++;
          } else {
            itemInfo.accountCount++;
          }

          const enrichedAcc = {
            ...acc,
            itemId,
            connectorName: itemInfo.connectorName,
            institutionName: realInstitution,
            itemInvestmentBalance,
          };
          accounts.push(enrichedAcc);
          rawAccountEntries.push(enrichedAcc);
        }

        if (resolvedInstitutions.size > 0 && isAggregatorConnector(itemInfo.connectorName)) {
          itemInfo.institutionName = Array.from(resolvedInstitutions).join(', ');
        }

        // Keep items that contributed unique accounts, are updating, or need reconnect
        // (Prune only empty dead USER_INPUT_TIMEOUT items from aborted attempts)
        const isActionableOrInProgress =
          itemInfo.status === 'UPDATING' ||
          itemInfo.status === 'WAITING_USER_INPUT' ||
          itemInfo.status === 'LOGIN_IN_PROGRESS' ||
          itemInfo.status === 'LOGIN_ERROR';
        const isDeadTimeout =
          itemInfo.executionStatus === 'USER_INPUT_TIMEOUT' && !contributedUniqueAccount;

        if ((contributedUniqueAccount || isActionableOrInProgress) && !isDeadTimeout) {
          items.push(itemInfo);
          activeItemIds.push(itemId);
        }
      }

      const hasAnyCreditCard = accounts.some((a) => {
        const t = String(a.type || '').toUpperCase();
        const s = String(a.subtype || '').toUpperCase();
        return t === 'CREDIT' || s.includes('CREDIT');
      });

      const transactions = [];
      const filteredStats = {
        credit_card_bill_payment: 0,
        investment_sweep: 0,
        same_person_transfer: 0,
        bank_card_bill_payment: 0,
      };

      // Pass 2: fetch full bills & transactions for each unique account
      for (const acc of rawAccountEntries) {
        const accType = String(acc.type || '').toUpperCase();
        const accSub = String(acc.subtype || '').toUpperCase();
        const isCredit = accType === 'CREDIT' || accSub.includes('CREDIT');
        const billsForAcc = [];

        if (isCredit) {
          try {
            const billRes = await fetch(
              `${PLUGGY_BASE}/bills?accountId=${encodeURIComponent(acc.id)}&pageSize=24`,
              { headers }
            );
            if (billRes.ok) {
              const billData = await billRes.json();
              for (const b of billData.results || []) {
                if (!b || !b.id || seenBillIds.has(b.id)) continue;
                seenBillIds.add(b.id);
                const enrichedBill = {
                  ...b,
                  pluggyAccountId: acc.id,
                  itemId: acc.itemId,
                };
                bills.push(enrichedBill);
                billsForAcc.push(enrichedBill);
              }
            }
          } catch (e) {
            warnings.push(`Aviso ao buscar faturas: ${e.message}`);
          }
        }

        const rawTxs = await fetchAccountTransactions(acc, {
          headers,
          fromDate,
          billsForAcc,
          maxPages: 10,
        });

        let accKeptCount = 0;
        let accRefundCount = 0;
        for (const tx of rawTxs) {
          if (!tx || !tx.id || seenTxIds.has(tx.id)) continue;
          seenTxIds.add(tx.id);

          const reason = getExclusionReason(tx, isCredit, hasAnyCreditCard);
          if (reason) {
            filteredStats[reason] = (filteredStats[reason] || 0) + 1;
            continue;
          }

          const ccMeta = tx.creditCardMetadata || {};
          const rawType = String(tx.type || '').toUpperCase();
          const normalizedType = isCredit
            ? rawType === 'CREDIT'
              ? 'CREDIT'
              : 'DEBIT'
            : rawType || (Number(tx.amount) < 0 ? 'DEBIT' : 'CREDIT');

          if (isCredit && normalizedType === 'CREDIT') {
            accRefundCount++;
          }

          transactions.push({
            ...tx,
            type: normalizedType,
            pluggyAccountId: acc.id,
            pluggyAccountType: acc.type,
            pluggyItemId: acc.itemId,
            pluggyBillId: tx.pluggyBillId || ccMeta.billId || null,
          });
          accKeptCount++;
        }

        console.log('[pluggySync] account summary', {
          accountId: acc.id,
          institution: acc.institutionName,
          name: acc.name,
          type: acc.type,
          subtype: acc.subtype,
          balance: acc.balance,
          creditLimit: acc.creditData?.creditLimit ?? null,
          availableCreditLimit: acc.creditData?.availableCreditLimit ?? null,
          txKept: accKeptCount,
          cardRefundsKept: accRefundCount,
          billsFound: billsForAcc.length,
        });
      }

      // Prune stale/filtered tx_of_* docs in Firestore using proper Timestamp parsing
      const keptDocIds = new Set(transactions.map((t) => `tx_of_${t.id}`));
      let prunedFirestoreTx = 0;
      let existingSeedTx = 0;
      let existingManualTx = 0;
      try {
        const txSnap = await userRef.collection('transactions').get();
        const docsToDelete = [];
        for (const doc of txSnap.docs) {
          const id = doc.id;
          if (id.startsWith('seed_')) {
            existingSeedTx++;
          } else if (id.startsWith('tx_of_')) {
            const data = doc.data() || {};
            const txDate = parseFirestoreDate(data.date);
            const inWindow = !txDate || txDate >= fromDateObj;
            if (inWindow && !keptDocIds.has(id)) {
              docsToDelete.push(doc.ref);
            }
          } else {
            existingManualTx++;
          }
        }
        for (let i = 0; i < docsToDelete.length; i += 400) {
          const batch = db.batch();
          const slice = docsToDelete.slice(i, i + 400);
          for (const ref of slice) {
            batch.delete(ref);
          }
          await batch.commit();
          prunedFirestoreTx += slice.length;
        }
      } catch (e) {
        console.log('[pluggySync] firestore prune warning', e.message);
      }

      await cfgRef.set(
        {
          itemIds: activeItemIds.length > 0 ? activeItemIds : itemIds.slice(0, 1),
          lastSyncedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
        { merge: true }
      );

      const diagnostics = {
        daysBack,
        itemsCount: items.length,
        prunedItems: Math.max(0, itemIds.length - activeItemIds.length),
        accountsCount: accounts.length,
        billsCount: bills.length,
        investmentsCount: investments.length,
        txCount: transactions.length,
        filteredStats,
        prunedFirestoreTx,
        existingSeedTx,
        existingManualTx,
        syncedAt: new Date().toISOString(),
      };

      console.log('[pluggySync] summary', { uid, ...diagnostics });

      return res.status(200).json({
        items,
        accounts,
        bills,
        transactions,
        investments,
        warnings,
        diagnostics,
      });
    } catch (err) {
      return res
        .status(err.status || 500)
        .json({ error: err.message || 'Internal error' });
    }
  }
);

/**
 * POST /pluggyDisconnectItem
 * Disconnects a single Open Finance bank item from the authenticated user's profile
 * and optionally purges its synced accounts, credit cards, and transactions in Firestore.
 */
exports.pluggyDisconnectItem = onRequest(
  {
    region: 'southamerica-east1',
    cors: true,
    secrets: [pluggyClientId, pluggyClientSecret],
  },
  async (req, res) => {
    try {
      if (req.method !== 'POST') {
        return res.status(405).json({ error: 'Method not allowed' });
      }
      const uid = await verifyUser(req);
      const body = req.body || {};
      const itemId = String(body.itemId || '').trim();
      const purgeData = body.purgeData !== false;
      const deleteInPluggy = body.deleteInPluggy === true;

      if (!itemId) {
        return res.status(400).json({ error: 'itemId é obrigatório.' });
      }

      const userRef = db.collection('users').doc(uid);
      const cfgRef = userRef.collection('open_finance').doc('config');
      const cfgSnap = await cfgRef.get();
      const currentIds = Array.isArray(cfgSnap.data()?.itemIds)
        ? cfgSnap.data().itemIds
        : [];
      const nextIds = currentIds.filter((id) => String(id).trim() !== itemId);

      await cfgRef.set({ itemIds: nextIds }, { merge: true });

      let purgedAccounts = 0;
      let purgedCards = 0;
      let purgedTransactions = 0;

      if (purgeData) {
        const accountIdsToRemove = new Set();
        const cardIdsToRemove = new Set();

        const accSnap = await userRef
          .collection('accounts')
          .where('external_item_id', '==', itemId)
          .get();
        for (const doc of accSnap.docs) {
          accountIdsToRemove.add(doc.id);
          await doc.ref.delete();
          purgedAccounts++;
        }

        const cardSnap = await userRef
          .collection('credit_cards')
          .where('external_item_id', '==', itemId)
          .get();
        for (const doc of cardSnap.docs) {
          cardIdsToRemove.add(doc.id);
          await doc.ref.delete();
          purgedCards++;
        }

        if (accountIdsToRemove.size > 0 || cardIdsToRemove.size > 0) {
          const txSnap = await userRef.collection('transactions').get();
          const refs = [];
          for (const doc of txSnap.docs) {
            if (!doc.id.startsWith('tx_of_')) continue;
            const d = doc.data() || {};
            if (
              accountIdsToRemove.has(d.account_id) ||
              cardIdsToRemove.has(d.credit_card_id)
            ) {
              refs.push(doc.ref);
            }
          }
          for (let i = 0; i < refs.length; i += 400) {
            const batch = db.batch();
            const slice = refs.slice(i, i + 400);
            for (const r of slice) batch.delete(r);
            await batch.commit();
            purgedTransactions += slice.length;
          }
        }
      }

      if (deleteInPluggy) {
        try {
          const apiKey = await getPluggyApiKey();
          await fetch(`${PLUGGY_BASE}/items/${encodeURIComponent(itemId)}`, {
            method: 'DELETE',
            headers: { 'X-API-KEY': apiKey, Accept: 'application/json' },
          });
        } catch (e) {
          console.log('[pluggyDisconnectItem] remote delete warning', e.message);
        }
      }

      return res.status(200).json({
        disconnected: true,
        itemId,
        remainingItemIds: nextIds,
        purgedAccounts,
        purgedCards,
        purgedTransactions,
      });
    } catch (err) {
      return res
        .status(err.status || 500)
        .json({ error: err.message || 'Internal error' });
    }
  }
);

/**
 * POST /pluggyWebhook
 * Receives automatic Pluggy Open Finance webhook events (`item/created`,
 * `item/updated`, `transactions/created`) and associates items with the user.
 */
exports.pluggyWebhook = onRequest(
  {
    region: 'southamerica-east1',
    cors: true,
  },
  async (req, res) => {
    try {
      const payload = req.body || {};
      const event = payload.event || 'unknown';
      const itemId = payload.itemId || payload.data?.id || null;
      const clientUserId =
        payload.clientUserId || payload.data?.clientUserId || null;

      console.log('[pluggyWebhook]', {
        event,
        itemId,
        hasClientUserId: Boolean(clientUserId),
      });

      if (clientUserId && itemId) {
        const cfgRef = db
          .collection('users')
          .doc(String(clientUserId))
          .collection('open_finance')
          .doc('config');
        await cfgRef.set(
          {
            itemIds: admin.firestore.FieldValue.arrayUnion(String(itemId)),
            lastWebhookEvent: event,
            lastWebhookAt: admin.firestore.FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
      }

      return res.status(200).json({ received: true, event });
    } catch (err) {
      return res.status(500).json({ error: err.message });
    }
  }
);

// Export pure helpers for unit testing without affecting Cloud Functions triggers
if (process.env.NODE_ENV === 'test') {
  exports._internals = {
    parseFirestoreDate,
    inferInstitutionName,
    isCreditCardBillPaymentEntry,
    getExclusionReason,
  };
}
