const STORAGE_KEYS = {
  positions: "stock-profit-web.positions.v1",
  settings: "stock-profit-web.settings.v1",
};

const SUFFIX_CURRENCY_MAP = {
  US: "USD",
  SW: "CHF",
  VX: "CHF",
  L: "GBP",
  DE: "EUR",
  DU: "EUR",
  F: "EUR",
  HM: "EUR",
  MU: "EUR",
  BE: "EUR",
  PA: "EUR",
  AS: "EUR",
  MC: "EUR",
  MI: "EUR",
  BR: "EUR",
  LS: "EUR",
  VI: "EUR",
  TO: "CAD",
  V: "CAD",
  OL: "NOK",
  ST: "SEK",
  CO: "DKK",
  HE: "EUR",
  IR: "EUR",
  HK: "HKD",
  AX: "AUD",
  NZ: "NZD",
  T: "JPY",
  K: "KRW",
};

const state = {
  positions: loadPositions(),
  settings: loadSettings(),
  market: {
    status: "idle",
    message: "Local storage aktiv",
    quotes: {},
    quoteErrors: {},
    rates: {},
    refreshedAt: null,
  },
  editingId: null,
};

const refs = {};

document.addEventListener("DOMContentLoaded", () => {
  cacheRefs();
  bindEvents();
  hydrateForms();
  render();

  if (state.positions.length) {
    refreshMarketData({ silent: true });
  }

  window.setInterval(() => {
    if (document.visibilityState === "visible" && state.positions.length) {
      refreshMarketData({ silent: true });
    }
  }, 300000);
});

function cacheRefs() {
  refs.summaryProfit = document.getElementById("summary-profit");
  refs.summaryInvested = document.getElementById("summary-invested");
  refs.summaryMarketValue = document.getElementById("summary-market-value");
  refs.statusBadge = document.getElementById("status-badge");
  refs.liveCount = document.getElementById("live-count");
  refs.lastRefresh = document.getElementById("last-refresh");
  refs.positionsList = document.getElementById("positions-list");
  refs.positionsEmpty = document.getElementById("positions-empty");
  refs.formMode = document.getElementById("form-mode");
  refs.zenToggleButton = document.getElementById("zen-toggle-button");
  refs.refreshButton = document.getElementById("refresh-button");
  refs.clearButton = document.getElementById("clear-button");
  refs.positionForm = document.getElementById("position-form");
  refs.settingsForm = document.getElementById("settings-form");
  refs.cancelEditButton = document.getElementById("cancel-edit-button");
  refs.saveButton = document.getElementById("save-button");
  refs.editId = document.getElementById("edit-id");
  refs.tickerInput = document.getElementById("ticker-input");
  refs.shareCountInput = document.getElementById("share-count-input");
  refs.purchaseAmountInput = document.getElementById("purchase-amount-input");
  refs.purchaseCurrencyInput = document.getElementById("purchase-currency-input");
  refs.marketCurrencyInput = document.getElementById("market-currency-input");
  refs.baseCurrencyInput = document.getElementById("base-currency-input");
}

function bindEvents() {
  refs.positionForm.addEventListener("submit", handlePositionSubmit);
  refs.settingsForm.addEventListener("submit", handleSettingsSubmit);
  refs.zenToggleButton.addEventListener("click", () => toggleZenMode());
  refs.refreshButton.addEventListener("click", () => refreshMarketData());
  refs.clearButton.addEventListener("click", handleClearAll);
  refs.cancelEditButton.addEventListener("click", resetEditor);
  refs.summaryProfit.addEventListener("click", () => {
    if (state.settings.zenMode) {
      toggleZenMode(false);
    }
  });

  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape" && state.settings.zenMode) {
      toggleZenMode(false);
    }
  });

  refs.positionsList.addEventListener("click", (event) => {
    const actionButton = event.target.closest("[data-action]");
    if (!actionButton) {
      return;
    }

    const { action, id } = actionButton.dataset;
    if (!id) {
      return;
    }

    if (action === "edit") {
      beginEdit(id);
      return;
    }

    if (action === "delete") {
      deletePosition(id);
    }
  });
}

function hydrateForms() {
  refs.baseCurrencyInput.value = state.settings.baseCurrency;
  refs.purchaseCurrencyInput.value = state.settings.baseCurrency;
}

function handlePositionSubmit(event) {
  event.preventDefault();

  const payload = readPositionForm();
  if (!payload) {
    return;
  }

  if (state.editingId) {
    state.positions = state.positions.map((position) =>
      position.id === state.editingId ? { ...payload, id: state.editingId } : position
    );
  } else {
    state.positions = [{ ...payload, id: createId() }, ...state.positions];
  }

  savePositions();
  resetEditor();
  render();

  refreshMarketData({ silent: true });
}

function handleSettingsSubmit(event) {
  event.preventDefault();

  const baseCurrency = normalizeCurrency(refs.baseCurrencyInput.value) || "CHF";
  const previousBaseCurrency = state.settings.baseCurrency;

  state.settings = {
    ...state.settings,
    baseCurrency,
  };

  saveSettings();

  if (baseCurrency !== previousBaseCurrency) {
    state.market = {
      status: "idle",
      message: "Marktdaten bereit zum Aktualisieren",
      quotes: {},
      quoteErrors: {},
      rates: {},
      refreshedAt: null,
    };
  }

  if (!refs.editId.value && !refs.purchaseCurrencyInput.value) {
    refs.purchaseCurrencyInput.value = baseCurrency;
  }

  render();

  if (state.positions.length) {
    refreshMarketData({ silent: true });
  }
}

function handleClearAll() {
  if (!state.positions.length) {
    return;
  }

  if (!window.confirm("Alle gespeicherten Käufe wirklich löschen?")) {
    return;
  }

  state.positions = [];
  state.market = {
    status: "idle",
    message: "Alles gelöscht",
    quotes: {},
    quoteErrors: {},
    rates: {},
    refreshedAt: null,
  };
  savePositions();
  resetEditor();
  render();
}

function readPositionForm() {
  const ticker = normalizeTicker(refs.tickerInput.value);
  const shareCount = parseDecimal(refs.shareCountInput.value);
  const purchaseAmount = parseDecimal(refs.purchaseAmountInput.value);
  const purchaseCurrency = normalizeCurrency(refs.purchaseCurrencyInput.value);
  const marketCurrencyOverride = normalizeCurrency(refs.marketCurrencyInput.value);

  if (!ticker || !Number.isFinite(shareCount) || shareCount <= 0 || !Number.isFinite(purchaseAmount) || purchaseAmount <= 0 || !purchaseCurrency) {
    window.alert("Bitte Ticker, Aktienzahl, Kaufbetrag und Kaufwährung korrekt ausfüllen.");
    return null;
  }

  return {
    ticker,
    shareCount,
    purchaseAmount,
    purchaseCurrency,
    marketCurrencyOverride,
  };
}

function beginEdit(id) {
  const position = state.positions.find((entry) => entry.id === id);
  if (!position) {
    return;
  }

  state.editingId = id;
  refs.editId.value = id;
  refs.tickerInput.value = position.ticker;
  refs.shareCountInput.value = formatPlainNumber(position.shareCount, 4);
  refs.purchaseAmountInput.value = formatPlainNumber(position.purchaseAmount, 2);
  refs.purchaseCurrencyInput.value = position.purchaseCurrency;
  refs.marketCurrencyInput.value = position.marketCurrencyOverride || "";
  refs.formMode.textContent = "Bearbeiten";
  refs.saveButton.textContent = "Änderungen speichern";
  refs.cancelEditButton.hidden = false;
  refs.tickerInput.focus();
}

function resetEditor() {
  state.editingId = null;
  refs.editId.value = "";
  refs.positionForm.reset();
  refs.formMode.textContent = "Neu";
  refs.saveButton.textContent = "Eintrag speichern";
  refs.cancelEditButton.hidden = true;
  refs.purchaseCurrencyInput.value = state.settings.baseCurrency;
}

function deletePosition(id) {
  const position = state.positions.find((entry) => entry.id === id);
  if (!position) {
    return;
  }

  if (!window.confirm(`Eintrag ${position.ticker} wirklich löschen?`)) {
    return;
  }

  state.positions = state.positions.filter((entry) => entry.id !== id);
  savePositions();

  if (state.editingId === id) {
    resetEditor();
  }

  render();
}

async function refreshMarketData({ silent = false } = {}) {
  if (!state.positions.length) {
    return;
  }

  state.market.status = "loading";
  if (!silent) {
    render();
  }

  const uniqueSymbols = [...new Set(state.positions.map((position) => quoteSymbol(position.ticker)).filter(Boolean))];
  const quotes = {};
  const quoteErrors = {};

  for (const symbol of uniqueSymbols) {
    try {
      const payload = await fetchStooqQuote(symbol);
      const price = Number(payload.close);
      if (!Number.isFinite(price)) {
        throw new Error("Kein lesbarer Kurs.");
      }

      quotes[symbol] = { price };
    } catch (error) {
      quoteErrors[symbol] = error instanceof Error ? error.message : "Kurs konnte nicht geladen werden.";
    }
  }

  const targetCurrencies = new Set();
  for (const position of state.positions) {
    targetCurrencies.add(position.purchaseCurrency);
    targetCurrencies.add(resolveMarketCurrency(position));
  }

  let rates = {};
  let message = "";

  try {
    rates = await fetchRates(state.settings.baseCurrency, targetCurrencies);
  } catch (error) {
    message = error instanceof Error ? error.message : "Wechselkurse konnten nicht geladen werden.";
  }

  const resolved = Object.keys(quotes).length;
  const total = uniqueSymbols.length;

  state.market = {
    status: "ready",
    message: message || `${resolved}/${total} Kurse live`,
    quotes,
    quoteErrors,
    rates,
    refreshedAt: new Date().toISOString(),
  };

  state.settings.lastRefresh = state.market.refreshedAt;
  saveSettings();
  render();
}

async function fetchRates(baseCurrency, targetCurrencies) {
  const normalizedBase = normalizeCurrency(baseCurrency);
  const normalizedTargets = [...targetCurrencies]
    .map((code) => normalizeCurrency(code))
    .filter((code) => code && code !== normalizedBase)
    .sort();

  if (!normalizedTargets.length) {
    return {};
  }

  const url = new URL("https://api.frankfurter.app/latest");
  url.searchParams.set("from", normalizedBase);
  url.searchParams.set("to", normalizedTargets.join(","));

  const payload = await fetchJSON(url.toString());
  if (!payload || typeof payload !== "object" || !payload.rates) {
    throw new Error(`Wechselkurse für ${normalizedBase} fehlen.`);
  }

  return payload.rates;
}

async function fetchJSON(url) {
  const response = await fetch(url, {
    headers: {
      Accept: "application/json, text/plain;q=0.9, */*;q=0.8",
    },
  });

  if (!response.ok) {
    throw new Error(`Request fehlgeschlagen (${response.status}).`);
  }

  return response.json();
}

function render() {
  const portfolio = computePortfolio();
  const baseCurrency = state.settings.baseCurrency;

  refs.summaryProfit.textContent = formatSignedMoney(portfolio.profit, baseCurrency);
  refs.summaryProfit.classList.toggle("is-positive", portfolio.profit >= 0);
  refs.summaryProfit.classList.toggle("is-negative", portfolio.profit < 0);
  document.body.classList.toggle("zen-mode", Boolean(state.settings.zenMode));
  refs.zenToggleButton.textContent = state.settings.zenMode ? "Zen beenden" : "Zen Mode";
  refs.summaryInvested.textContent = formatMoney(portfolio.invested, baseCurrency);
  refs.summaryMarketValue.textContent = formatMoney(portfolio.marketValue, baseCurrency);
  refs.statusBadge.textContent = marketStatusLabel();
  refs.liveCount.textContent = portfolio.totalPositions
    ? `${portfolio.resolvedPositions}/${portfolio.totalPositions} Positionen live`
    : "0 Positionen";
  refs.lastRefresh.textContent = state.market.refreshedAt
    ? `Stand ${formatDateTime(state.market.refreshedAt)}`
    : "Noch nicht aktualisiert";

  refs.refreshButton.disabled = state.market.status === "loading";
  refs.refreshButton.textContent = state.market.status === "loading" ? "Lädt..." : "Aktualisieren";

  refs.positionsEmpty.hidden = state.positions.length > 0;
  refs.positionsList.innerHTML = state.positions.map((position) => renderPositionCard(position, portfolio.snapshotsById[position.id])).join("");
}

function computePortfolio() {
  const snapshotsById = {};
  let invested = 0;
  let marketValue = 0;
  let profit = 0;
  let resolvedPositions = 0;

  for (const position of state.positions) {
    const symbol = quoteSymbol(position.ticker);
    const quoteRecord = state.market.quotes[symbol] || null;
    const quoteError = state.market.quoteErrors[symbol] || "";
    const purchaseInBase = convertToBase(position.purchaseAmount, position.purchaseCurrency);
    const marketCurrency = resolveMarketCurrency(position);
    const currentValue = quoteRecord ? quoteRecord.price * position.shareCount : null;
    const marketValueInBase = currentValue == null ? null : convertToBase(currentValue, marketCurrency);
    const profitInBase = purchaseInBase != null && marketValueInBase != null ? marketValueInBase - purchaseInBase : null;

    if (purchaseInBase != null) {
      invested += purchaseInBase;
    }
    if (marketValueInBase != null) {
      marketValue += marketValueInBase;
    }
    if (profitInBase != null) {
      profit += profitInBase;
      resolvedPositions += 1;
    }

    let status = "";
    if (quoteError) {
      status = quoteError;
    } else if (!quoteRecord) {
      status = "Kein Kurs geladen.";
    } else if (purchaseInBase == null || marketValueInBase == null) {
      status = "Wert konnte nicht umgerechnet werden.";
    } else {
      status = `${formatMoney(quoteRecord.price, marketCurrency)} pro Aktie`;
    }

    snapshotsById[position.id] = {
      purchaseInBase,
      marketValueInBase,
      profitInBase,
      marketCurrency,
      currentValue,
      status,
    };
  }

  return {
    invested,
    marketValue,
    profit,
    resolvedPositions,
    totalPositions: state.positions.length,
    snapshotsById,
  };
}

function renderPositionCard(position, snapshot) {
  const profitClass =
    snapshot.profitInBase == null ? "" : snapshot.profitInBase >= 0 ? "is-positive" : "is-negative";

  return `
    <article class="position-card">
      <div class="position-top">
        <div>
          <h3 class="position-symbol">${escapeHTML(position.ticker)}</h3>
          <div class="position-subtitle">
            ${escapeHTML(formatPlainNumber(position.shareCount, 4))} Aktien · Kauf ${escapeHTML(formatMoney(position.purchaseAmount, position.purchaseCurrency))}
          </div>
        </div>
        <div class="position-profit ${profitClass}">
          ${snapshot.profitInBase == null ? "—" : escapeHTML(formatSignedMoney(snapshot.profitInBase, state.settings.baseCurrency))}
        </div>
      </div>

      <div class="position-bottom">
        <div>
          <div class="position-line">
            Marktwert ${snapshot.marketValueInBase == null ? "—" : escapeHTML(formatMoney(snapshot.marketValueInBase, state.settings.baseCurrency))}
          </div>
          <div class="position-status">${escapeHTML(snapshot.status)}</div>
        </div>

        <div class="position-actions">
          <button class="mini-button" type="button" data-action="edit" data-id="${escapeHTML(position.id)}">Bearbeiten</button>
          <button class="mini-button" type="button" data-action="delete" data-id="${escapeHTML(position.id)}">Löschen</button>
        </div>
      </div>
    </article>
  `;
}

function marketStatusLabel() {
  if (state.market.status === "loading") {
    return "Lade Marktdaten";
  }
  return state.market.message || "Marktdaten bereit";
}

function convertToBase(amount, currency) {
  const normalizedCurrency = normalizeCurrency(currency);
  const normalizedBase = normalizeCurrency(state.settings.baseCurrency);

  if (!normalizedCurrency || !normalizedBase) {
    return null;
  }
  if (normalizedCurrency === normalizedBase) {
    return amount;
  }

  const rate = Number(state.market.rates[normalizedCurrency]);
  if (!Number.isFinite(rate) || rate === 0) {
    return null;
  }

  return amount / rate;
}

function quoteSymbol(ticker) {
  return normalizeTicker(ticker);
}

function resolveMarketCurrency(position) {
  const override = normalizeCurrency(position.marketCurrencyOverride);
  if (override) {
    return override;
  }

  const symbol = normalizeTicker(position.ticker);
  if (!symbol.includes(".")) {
    return "USD";
  }

  const suffix = symbol.split(".").pop() || "";
  return SUFFIX_CURRENCY_MAP[suffix] || position.purchaseCurrency || "USD";
}

function loadPositions() {
  try {
    const raw = JSON.parse(localStorage.getItem(STORAGE_KEYS.positions) || "[]");
    if (!Array.isArray(raw)) {
      return [];
    }
    return raw
      .map(normalizePosition)
      .filter((position) => position.ticker && Number.isFinite(position.shareCount) && Number.isFinite(position.purchaseAmount));
  } catch {
    return [];
  }
}

function loadSettings() {
  try {
    const raw = JSON.parse(localStorage.getItem(STORAGE_KEYS.settings) || "{}");
    return {
      baseCurrency: normalizeCurrency(raw.baseCurrency) || "CHF",
      lastRefresh: typeof raw.lastRefresh === "string" ? raw.lastRefresh : null,
      zenMode: Boolean(raw.zenMode),
    };
  } catch {
    return {
      baseCurrency: "CHF",
      lastRefresh: null,
      zenMode: false,
    };
  }
}

function savePositions() {
  localStorage.setItem(STORAGE_KEYS.positions, JSON.stringify(state.positions));
}

function saveSettings() {
  localStorage.setItem(STORAGE_KEYS.settings, JSON.stringify(state.settings));
}

function normalizePosition(raw) {
  return {
    id: typeof raw.id === "string" ? raw.id : createId(),
    ticker: normalizeTicker(raw.ticker),
    shareCount: Number(raw.shareCount),
    purchaseAmount: Number(raw.purchaseAmount),
    purchaseCurrency: normalizeCurrency(raw.purchaseCurrency) || "USD",
    marketCurrencyOverride: normalizeCurrency(raw.marketCurrencyOverride),
  };
}

function normalizeTicker(value) {
  const normalized = String(value || "")
    .trim()
    .replace(/\s+/g, "")
    .toUpperCase();
  if (!normalized) {
    return "";
  }
  if (normalized.includes(".")) {
    return normalized;
  }
  return `${normalized}.US`;
}

function normalizeCurrency(value) {
  return String(value || "")
    .toUpperCase()
    .replace(/[^A-Z]/g, "")
    .slice(0, 3);
}

function parseDecimal(value) {
  const normalized = String(value || "")
    .trim()
    .replace(/\s+/g, "")
    .replace(",", ".");
  const parsed = Number.parseFloat(normalized);
  return Number.isFinite(parsed) ? parsed : Number.NaN;
}

function formatMoney(value, code) {
  return `${formatDecimal(value, 2)} ${normalizeCurrency(code)}`;
}

function formatSignedMoney(value, code) {
  const sign = value > 0 ? "+" : value < 0 ? "-" : "";
  return `${sign}${formatDecimal(Math.abs(value), 2)} ${normalizeCurrency(code)}`;
}

function formatDecimal(value, digits) {
  return new Intl.NumberFormat("de-CH", {
    minimumFractionDigits: digits,
    maximumFractionDigits: digits,
  }).format(Number.isFinite(value) ? value : 0);
}

function formatPlainNumber(value, digits) {
  return Number(value).toFixed(digits).replace(/\.?0+$/, "");
}

function formatDateTime(value) {
  return new Intl.DateTimeFormat("de-CH", {
    dateStyle: "medium",
    timeStyle: "short",
  }).format(new Date(value));
}

function createId() {
  if (window.crypto && typeof window.crypto.randomUUID === "function") {
    return window.crypto.randomUUID();
  }
  return `position-${Date.now()}-${Math.random().toString(16).slice(2)}`;
}

function escapeHTML(value) {
  return String(value)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

function toggleZenMode(forceValue) {
  state.settings.zenMode = typeof forceValue === "boolean" ? forceValue : !state.settings.zenMode;
  saveSettings();
  render();
}

async function fetchStooqQuote(symbol) {
  const upstream = `http://stooq.com/q/l/?s=${encodeURIComponent(symbol.toLowerCase())}&i=d&f=sd2t2ohlcv&e=json`;
  const proxyURL = `https://r.jina.ai/http://${upstream.replace(/^http:\/\//, "")}`;
  const response = await fetch(proxyURL, {
    headers: {
      Accept: "text/plain",
      "X-Requested-With": "stock-profit-pages",
    },
  });

  if (!response.ok) {
    throw new Error(`Kurs-Request fehlgeschlagen (${response.status}).`);
  }

  const text = await response.text();
  const payload = parseEmbeddedJSON(text);
  const firstSymbol = payload?.symbols?.[0];

  if (!firstSymbol || !firstSymbol.symbol) {
    throw new Error("Antwort enthielt keinen Ticker.");
  }

  return firstSymbol;
}

function parseEmbeddedJSON(text) {
  const start = text.indexOf("{");
  const end = text.lastIndexOf("}");
  if (start === -1 || end === -1 || end <= start) {
    throw new Error("Keine JSON-Daten gefunden.");
  }

  const candidate = text.slice(start, end + 1);
  try {
    return JSON.parse(candidate);
  } catch {
    throw new Error("JSON konnte nicht gelesen werden.");
  }
}
