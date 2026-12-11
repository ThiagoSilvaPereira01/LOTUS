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
            lastUpdatedAt: itemJson.lastUpdatedAt || null,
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

        for (const acc of itemAccounts) {
          accounts.push({ ...acc, itemId, institutionName });

          let txRes = await fetch(
            `${PLUGGY_BASE}/v2/transactions?accountId=${encodeURIComponent(acc.id)}&from=${fromDate}&pageSize=100`,
            { headers }
          );
          if (txRes.status === 404) {
            txRes = await fetch(
              `${PLUGGY_BASE}/transactions?accountId=${encodeURIComponent(acc.id)}&from=${fromDate}&pageSize=100`,
              { headers }
            );
          }
          if (txRes.ok) {
            const txData = await txRes.json();
            for (const tx of txData.results || []) {
              transactions.push({
                ...tx,
                pluggyAccountId: acc.id,
                pluggyAccountType: acc.type,
                pluggyItemId: itemId,
              });
            }
          }
        }
      }

      await cfgRef.set(
        {
          itemIds,
          lastSyncedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
        { merge: true }
      );

      return res.status(200).json({ items, accounts, transactions, warnings });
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
