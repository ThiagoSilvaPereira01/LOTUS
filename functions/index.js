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
 * Filters out Open Finance noise that distorts personal Receitas / Despesas:
 * - Credit card CREDIT entries (bill payments & card credits are not salary/income)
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
      return 'credit_card_credit';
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
      desc.includes('fatura cartao') ||
      desc.includes('pagamento fatura') ||
      desc.includes('pagamento de fatura') ||
      desc.includes('pag fatura') ||
      desc.includes('bradescard') ||
      desc.includes('cartao de credito') ||
      desc.includes('cartao credito') ||
      desc.includes('visa platinum') ||
      desc.includes('deb aut cartao') ||
      desc.includes('debito automatico cartao');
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
 * POST /pluggyConnectToken
 * Generates a short-lived Pluggy Connect Token for the authenticated Firebase user.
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
      const payload = {
        options: {
          clientUserId: uid,
          ...(body.webhookUrl ? { webhookUrl: body.webhookUrl } : {}),
        },
        ...(body.itemId ? { itemId: body.itemId } : {}),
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
 * Registers a newly connected itemId (if provided), deduplicates items/accounts,
 * filters Open Finance noise (bill payments, Invest Fácil sweeps, same-person
 * transfers), prunes stale tx_of_* docs in Firestore, and returns clean data.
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
      const daysBack = Number(body.daysBack || 90);

      const userRef = db.collection('users').doc(uid);
      const cfgRef = userRef.collection('open_finance').doc('config');
      const cfgSnap = await cfgRef.get();
      const storedItemIds = Array.isArray(cfgSnap.data()?.itemIds)
        ? cfgSnap.data().itemIds
        : [];

      const incomingIds = Array.isArray(body.itemIds) ? body.itemIds : [];
      if (body.itemId && typeof body.itemId === 'string') {
        incomingIds.push(body.itemId);
      }

      // Process newest items first so a fresh MeuPluggy item wins over older duplicates
      const itemIds = Array.from(
        new Set(
          [...incomingIds, ...storedItemIds.slice().reverse()]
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
          warnings: ['Nenhum banco conectado ainda.'],
        });
      }

      const apiKey = await getPluggyApiKey();
      const headers = { 'X-API-KEY': apiKey, Accept: 'application/json' };
      const fromDateObj = new Date(Date.now() - daysBack * 86400 * 1000);
      const fromDate = fromDateObj.toISOString().slice(0, 10);

      const items = [];
      const activeItemIds = [];
      const accounts = [];
      const seenAccountIds = new Set();
      const seenBillIds = new Set();
      const seenTxIds = new Set();
      const bills = [];
      const rawAccountEntries = [];
      const warnings = [];

      // Pass 1: fetch items & deduplicated accounts across all itemIds
      for (const itemId of itemIds) {
        let itemInfo = null;
        const itemRes = await fetch(`${PLUGGY_BASE}/items/${itemId}`, {
          headers,
        });
        if (itemRes.ok) {
          const itemJson = await itemRes.json();
          itemInfo = {
            id: itemJson.id || itemId,
            institutionName: itemJson.connector?.name || 'Banco Open Finance',
            status: itemJson.status || 'UPDATED',
            executionStatus: itemJson.executionStatus || null,
            products: itemJson.connector?.products || [],
            lastUpdatedAt: itemJson.lastUpdatedAt || null,
          };
          console.log('[pluggySync] item', {
            itemId,
            bank: itemInfo.institutionName,
            status: itemInfo.status,
            executionStatus: itemInfo.executionStatus,
          });
        } else {
          warnings.push(`Falha ao ler item ${itemId} (HTTP ${itemRes.status})`);
          continue;
        }

        const accRes = await fetch(
          `${PLUGGY_BASE}/accounts?itemId=${encodeURIComponent(itemId)}`,
          { headers }
        );
        if (!accRes.ok) {
          warnings.push(
            `Falha ao listar contas do item ${itemId} (HTTP ${accRes.status})`
          );
          continue;
        }
        const accData = await accRes.json();
        const itemAccounts = accData.results || [];
        const institutionName = itemInfo.institutionName || 'Banco';

        let contributedUniqueAccount = false;
        for (const acc of itemAccounts) {
          if (!acc || !acc.id || seenAccountIds.has(acc.id)) continue;
          seenAccountIds.add(acc.id);
          contributedUniqueAccount = true;
          const enrichedAcc = { ...acc, itemId, institutionName };
          accounts.push(enrichedAcc);
          rawAccountEntries.push(enrichedAcc);
        }

        // Keep only items that have unique accounts or are still in progress
        const isInProgress =
          itemInfo.status === 'UPDATING' ||
          itemInfo.status === 'WAITING_USER_INPUT' ||
          itemInfo.status === 'LOGIN_IN_PROGRESS';
        if (contributedUniqueAccount || isInProgress) {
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
        credit_card_credit: 0,
        investment_sweep: 0,
        same_person_transfer: 0,
        bank_card_bill_payment: 0,
      };

      // Pass 2: fetch bills & filtered transactions for each unique account
      for (const acc of rawAccountEntries) {
        const accType = String(acc.type || '').toUpperCase();
        const accSub = String(acc.subtype || '').toUpperCase();
        const isCredit = accType === 'CREDIT' || accSub.includes('CREDIT');
        let accountBillsCount = 0;

        if (isCredit) {
          try {
            const billRes = await fetch(
              `${PLUGGY_BASE}/bills?accountId=${encodeURIComponent(acc.id)}&pageSize=12`,
              { headers }
            );
            if (billRes.ok) {
              const billData = await billRes.json();
              for (const b of billData.results || []) {
                if (!b || !b.id || seenBillIds.has(b.id)) continue;
                seenBillIds.add(b.id);
                bills.push({
                  ...b,
                  pluggyAccountId: acc.id,
                  itemId: acc.itemId,
                });
                accountBillsCount++;
              }
            }
          } catch (e) {
            warnings.push(`Aviso ao buscar faturas: ${e.message}`);
          }
        }

        let accKeptCount = 0;
        let nextUrl = `${PLUGGY_BASE}/v2/transactions?accountId=${encodeURIComponent(acc.id)}&dateFrom=${fromDate}`;
        for (let page = 0; page < 4 && nextUrl; page++) {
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
          const results = txData.results || [];
          for (const tx of results) {
            if (!tx || !tx.id || seenTxIds.has(tx.id)) continue;
            seenTxIds.add(tx.id);

            const reason = getExclusionReason(tx, isCredit, hasAnyCreditCard);
            if (reason) {
              filteredStats[reason] = (filteredStats[reason] || 0) + 1;
              continue;
            }

            const ccMeta = tx.creditCardMetadata || {};
            const normalizedType = isCredit
              ? 'DEBIT'
              : String(tx.type || '').toUpperCase() ||
                (Number(tx.amount) < 0 ? 'DEBIT' : 'CREDIT');

            transactions.push({
              ...tx,
              type: normalizedType,
              pluggyAccountId: acc.id,
              pluggyAccountType: acc.type,
              pluggyItemId: acc.itemId,
              pluggyBillId: ccMeta.billId || null,
            });
            accKeptCount++;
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

        console.log('[pluggySync] account summary', {
          accountId: acc.id,
          name: acc.name,
          type: acc.type,
          subtype: acc.subtype,
          balance: acc.balance,
          txKept: accKeptCount,
          billsFound: accountBillsCount,
        });
      }

      // Prune stale/filtered tx_of_* docs directly in Firestore so even older APKs see clean totals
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
            const txDate = data.date ? new Date(data.date) : null;
            const inWindow = !txDate || txDate >= fromDateObj;
            if (inWindow && !keptDocIds.has(id)) {
              docsToDelete.push(doc.ref);
            }
          } else {
            existingManualTx++;
          }
        }
        // Delete in batches of 400
        for (let i = 0; i < docsToDelete.length; i += 400) {
          const batch = db.batch();
          for (const ref of docsToDelete.slice(i, i + 400)) {
            batch.delete(ref);
          }
          await batch.commit();
          prunedFirestoreTx += docsToDelete.slice(i, i + 400).length;
        }
      } catch (e) {
        console.log('[pluggySync] firestore prune warning', e.message);
      }

      // Compute current-month clean totals for diagnostic logging
      const now = new Date();
      const curYear = now.getUTCFullYear();
      const curMonth = now.getUTCMonth();
      let curMonthIncome = 0;
      let curMonthExpense = 0;
      for (const tx of transactions) {
        const d = tx.date ? new Date(tx.date) : null;
        if (!d || d.getUTCFullYear() !== curYear || d.getUTCMonth() !== curMonth) {
          continue;
        }
        const amt = Math.abs(Number(tx.amount || 0));
        if (String(tx.type).toUpperCase() === 'DEBIT') {
          curMonthExpense += amt;
        } else {
          curMonthIncome += amt;
        }
      }

      await cfgRef.set(
        {
          itemIds: activeItemIds.length > 0 ? activeItemIds : itemIds.slice(0, 1),
          lastSyncedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
        { merge: true }
      );

      console.log('[pluggySync] summary', {
        uid,
        itemsCount: items.length,
        prunedItems: itemIds.length - activeItemIds.length,
        accountsCount: accounts.length,
        billsCount: bills.length,
        txCount: transactions.length,
        filteredStats,
        prunedFirestoreTx,
        existingSeedTx,
        existingManualTx,
        curMonthIncome: Number(curMonthIncome.toFixed(2)),
        curMonthExpense: Number(curMonthExpense.toFixed(2)),
      });

      return res
        .status(200)
        .json({ items, accounts, bills, transactions, warnings });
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
