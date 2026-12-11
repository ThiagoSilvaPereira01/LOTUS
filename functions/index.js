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
 * Registers a newly connected itemId (if provided) and fetches all accounts,
 * credit cards, and recent transactions for the user's connected items.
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

      const cfgRef = db
        .collection('users')
        .doc(uid)
        .collection('open_finance')
        .doc('config');
      const cfgSnap = await cfgRef.get();
      const storedItemIds = Array.isArray(cfgSnap.data()?.itemIds)
        ? cfgSnap.data().itemIds
        : [];

      const incomingIds = Array.isArray(body.itemIds) ? body.itemIds : [];
      if (body.itemId && typeof body.itemId === 'string') {
        incomingIds.push(body.itemId);
      }

      const itemIds = Array.from(
        new Set(
          [...storedItemIds, ...incomingIds]
            .map((v) => String(v || '').trim())
            .filter(Boolean)
        )
      );

      if (itemIds.length === 0) {
        return res.status(200).json({
          items: [],
          accounts: [],
          transactions: [],
          warnings: ['Nenhum banco conectado ainda.'],
        });
      }

      const apiKey = await getPluggyApiKey();
      const headers = { 'X-API-KEY': apiKey, Accept: 'application/json' };
      const fromDate = new Date(Date.now() - daysBack * 86400 * 1000)
        .toISOString()
        .slice(0, 10);

      const items = [];
      const accounts = [];
      const transactions = [];
      const bills = [];
      const warnings = [];

      for (const itemId of itemIds) {
        const itemRes = await fetch(`${PLUGGY_BASE}/items/${itemId}`, {
          headers,
        });
        if (itemRes.ok) {
          const itemJson = await itemRes.json();
          items.push({
            id: itemJson.id || itemId,
            institutionName: itemJson.connector?.name || 'Banco Open Finance',
            status: itemJson.status || 'UPDATED',
            executionStatus: itemJson.executionStatus || null,
            products: itemJson.connector?.products || [],
            lastUpdatedAt: itemJson.lastUpdatedAt || null,
          });
          console.log('[pluggySync] item', {
            itemId,
            bank: itemJson.connector?.name,
            status: itemJson.status,
            executionStatus: itemJson.executionStatus,
          });
        } else {
          warnings.push(`Falha ao ler item ${itemId} (HTTP ${itemRes.status})`);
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
        const institutionName =
          items.find((i) => i.id === itemId)?.institutionName || 'Banco';

        console.log(
          '[pluggySync] accounts',
          itemAccounts.map((a) => ({
            id: a.id,
            type: a.type,
            subtype: a.subtype,
            name: a.name,
            hasCreditData: Boolean(a.creditData),
          }))
        );

        for (const acc of itemAccounts) {
          accounts.push({ ...acc, itemId, institutionName });

          // Fetch structured credit card bills if this is a credit account
          const accType = String(acc.type || '').toUpperCase();
          const accSub = String(acc.subtype || '').toUpperCase();
          const isCredit = accType === 'CREDIT' || accSub.includes('CREDIT');
          const accountBills = [];

          if (isCredit) {
            try {
              const billRes = await fetch(
                `${PLUGGY_BASE}/bills?accountId=${encodeURIComponent(acc.id)}&pageSize=12`,
                { headers }
              );
              if (billRes.ok) {
                const billData = await billRes.json();
                for (const b of billData.results || []) {
                  const enriched = { ...b, pluggyAccountId: acc.id, itemId };
                  bills.push(enriched);
                  accountBills.push(enriched);
                }
              } else {
                console.log('[pluggySync] bills HTTP error', acc.id, billRes.status);
              }
            } catch (e) {
              warnings.push(`Aviso ao buscar faturas: ${e.message}`);
            }
          }

          // Fetch transactions: use standard /transactions first (works on all plans),
          // falling back to /v2/transactions if needed, with pagination (up to 3 pages).
          const seenAccTxIds = new Set();
          const pushTx = (tx, fallbackBillId = null) => {
            if (!tx || !tx.id || seenAccTxIds.has(tx.id)) return;
            seenAccTxIds.add(tx.id);
            const ccMeta = tx.creditCardMetadata || {};
            transactions.push({
              ...tx,
              pluggyAccountId: acc.id,
              pluggyAccountType: acc.type,
              pluggyItemId: itemId,
              pluggyBillId: ccMeta.billId || fallbackBillId || null,
            });
          };

          let fetchedAny = false;
          for (let page = 1; page <= 3; page++) {
            let txRes = await fetch(
              `${PLUGGY_BASE}/transactions?accountId=${encodeURIComponent(acc.id)}&from=${fromDate}&pageSize=100&page=${page}`,
              { headers }
            );
            if (!txRes.ok && page === 1) {
              console.log(
                '[pluggySync] /transactions status',
                acc.id,
                txRes.status
              );
              txRes = await fetch(
                `${PLUGGY_BASE}/v2/transactions?accountId=${encodeURIComponent(acc.id)}&from=${fromDate}&pageSize=100`,
                { headers }
              );
              if (!txRes.ok) {
                console.log(
                  '[pluggySync] /v2/transactions status',
                  acc.id,
                  txRes.status
                );
                break;
              }
            }
            if (!txRes.ok) break;
            const txData = await txRes.json();
            const results = txData.results || [];
            if (results.length > 0) fetchedAny = true;
            for (const tx of results) {
              pushTx(tx);
            }
            const totalPages = Number(txData.totalPages || 1);
            if (page >= totalPages || results.length < 100) break;
          }

          // Fallback for credit cards where transactions are only returned per billId
          if (isCredit && !fetchedAny && accountBills.length > 0) {
            for (const b of accountBills.slice(0, 4)) {
              const bTxRes = await fetch(
                `${PLUGGY_BASE}/transactions?accountId=${encodeURIComponent(acc.id)}&billId=${encodeURIComponent(b.id)}&pageSize=100`,
                { headers }
              );
              if (bTxRes.ok) {
                const bTxData = await bTxRes.json();
                for (const tx of bTxData.results || []) {
                  pushTx(tx, b.id);
                }
              }
            }
          }

          console.log('[pluggySync] account tx count', {
            accountId: acc.id,
            name: acc.name,
            type: acc.type,
            txFound: seenAccTxIds.size,
            billsFound: accountBills.length,
          });
        }
      }

      await cfgRef.set(
        {
          itemIds,
          lastSyncedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
        { merge: true }
      );

      console.log('[pluggySync] summary', {
        uid,
        itemsCount: items.length,
        accountsCount: accounts.length,
        creditAccountsCount: accounts.filter(
          (a) =>
            String(a.type || '').toUpperCase() === 'CREDIT' ||
            String(a.subtype || '').toUpperCase().includes('CREDIT')
        ).length,
        billsCount: bills.length,
        txCount: transactions.length,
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

      console.log('[pluggyWebhook]', { event, itemId, hasClientUserId: Boolean(clientUserId) });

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
