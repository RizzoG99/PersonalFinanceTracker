# Scheda App Store, versione 1.0

Bozza da rivedere. I testi nei riquadri sono pronti da incollare in App Store Connect. Tra parentesi c'è il limite di caratteri.

| Campo | Italiano | Inglese |
|---|---|---|
| URL privacy | https://pft.gabrielerizzo.dev/privacy | https://pft.gabrielerizzo.dev/privacy/en |
| URL supporto | https://pft.gabrielerizzo.dev/support | https://pft.gabrielerizzo.dev/support/en |

Categoria principale: Finanza. Copyright: 2026 Gabriele Rizzo.

Il nome sulla schermata Home è "Personal Finance". Il nome in App Store deve essere unico: tieni quello già registrato per la beta, se ti va bene.

## Italiano

### Sottotitolo IT (30)

```text
Spese e budget fino alla paga
```

### Testo promozionale IT (170)

```text
Scopri quanto puoi spendere fino al prossimo stipendio. Registra le spese, scansiona gli scontrini e tieni d'occhio i budget, senza creare un account.
```

### Parole chiave IT (100)

```text
bilancio,risparmio,entrate,uscite,soldi,scontrino,ricorrenti,obiettivi,viaggi,widget,csv,conti
```

### Descrizione IT (4000)

```text
Quanto puoi spendere, da oggi al prossimo stipendio?

Personal Finance segue il tuo ciclo di paga, non il calendario. Scegli il giorno in cui inizia il tuo mese, registra entrate e uscite e l'app calcola quanto ti resta, tenendo conto dei pagamenti ricorrenti in arrivo.

REGISTRA IN POCHI SECONDI
• Aggiungi una spesa o un'entrata con importo, categoria, data e nota
• Scansiona uno scontrino: l'app propone importo, data, negozio e categoria, e tu controlli prima di salvare
• Chiedi a Siri di aggiungere una transazione
• Importa i movimenti da un file CSV o Excel

PIANIFICA
• Budget mensili per categoria
• Pagamenti ed entrate ricorrenti, con le prossime scadenze
• Obiettivi di risparmio, con una stima di quando li raggiungerai
• "E se spendessi…": prova una spesa prima di farla

CAPISCI DOVE VANNO I SOLDI
• Ripartizione delle spese per categoria e andamento nel tempo
• Riepilogo di ogni ciclo di paga
• Un punteggio che riassume la tua situazione finanziaria
• Spese raggruppate per viaggio, con il costo giornaliero
• Ricerca e filtri per tipo, data e importo

SEMPRE A PORTATA DI MANO
• Widget per vedere quanto puoi spendere, fare il check-in quotidiano e scansionare uno scontrino
• Promemoria giornaliero, all'ora che preferisci
• Un layout pensato per iPad
• Tema chiaro e scuro

I TUOI DATI RESTANO TUOI
• Nessun account da creare, nessuna pubblicità
• I movimenti restano sul dispositivo e non vengono inviati a server dello sviluppatore
• Accesso protetto da PIN, con Face ID o Touch ID se lo attivi
• Backup cifrato di movimenti, ricorrenze e viaggi nel tuo iCloud, se iCloud Drive è attivo
• Esporta i movimenti in CSV o Excel quando vuoi

L'app non si collega alla tua banca: i movimenti li inserisci o li importi tu.

Per suggerire la categoria di uno scontrino, l'app può cercare il negozio su Apple Mappe usando il nome e l'indirizzo stampati. L'immagine e l'importo non vengono inviati.

I calcoli e le previsioni si basano sui dati che inserisci e non sono una consulenza finanziaria.
```

## English

### Subtitle EN (30)

```text
Budget from payday to payday
```

### Promotional text EN (170)

```text
See how much you can spend until your next payday. Log expenses, scan receipts and keep an eye on your budgets, with no account to create.
```

### Keywords EN (100)

```text
expense,spending,money,savings,income,receipt,scanner,bills,recurring,goals,travel,csv,widget,salary
```

### Description EN (4000)

```text
How much can you spend between now and your next payday?

Personal Finance follows your pay cycle, not the calendar. Choose the day your month starts, log your income and expenses, and the app works out what's left, taking upcoming recurring payments into account.

LOG IT IN SECONDS
• Add an expense or income with amount, category, date and note
• Scan a receipt: the app suggests the amount, date, shop and category, and you check them before saving
• Ask Siri to add a transaction
• Import transactions from a CSV or Excel file

PLAN AHEAD
• Monthly budgets by category
• Recurring payments and income, with what's coming up next
• Savings goals, with an estimate of when you'll get there
• "What if I spend…": try out a purchase before you make it

SEE WHERE YOUR MONEY GOES
• Spending by category and trends over time
• A recap of every pay cycle
• A score that sums up your financial health
• Expenses grouped by trip, with the cost per day
• Search and filter by type, date and amount

ALWAYS WITHIN REACH
• Widgets to see what's safe to spend, do your daily check-in and scan a receipt
• A daily reminder at the time you choose
• A layout designed for iPad
• Light and dark appearance

YOUR DATA STAYS YOURS
• No account to create, no ads
• Your transactions stay on your device and are not sent to the developer's servers
• Protected by a PIN, with Face ID or Touch ID if you turn it on
• Encrypted backup of transactions, recurring payments and trips to your own iCloud, when iCloud Drive is on
• Export your transactions to CSV or Excel whenever you like

The app does not connect to your bank: you enter or import your transactions yourself.

To suggest a category for a receipt, the app may look up the shop on Apple Maps using its printed name and address. The image and the amount are not sent.

Calculations and forecasts are based on the data you enter and are not financial advice.
```

## Note per la revisione

Vanno scritte in inglese. In App Store Connect lascia disattivato "Sign-in required" e inserisci nome, telefono ed email di contatto.

### Review notes (4000)

```text
Personal Finance is a manual income and expense tracker. There is no account or sign-in, no in-app purchase and no connection to a bank. It does not move money or offer financial products.

FIRST LAUNCH
1. Choose any 4-digit PIN and enter it again to confirm. The PIN is created on the device; there is no default PIN.
2. Face ID / Touch ID: turn it on or tap Skip.
3. Name: optional, tap Continue.
4. If the iCloud account already holds a backup from this app, it offers to restore it. Tap Skip.
5. Close the "What's New" sheet if it appears.

The app starts with default categories and no transactions.

SUGGESTED TEST
1. Add an income, for example 2000 in a salary category, dated today.
2. Add an expense, for example 25 in a groceries category.
3. Home shows the balance and Safe to Spend, the amount left until the next pay cycle.
4. Activity lists the transactions, with search and filters.
5. Plan contains recurring payments, budgets and goals. On iPad these are separate items in the sidebar.
6. Insights needs some history: with only a few transactions, several cards show an empty state by design.

RECEIPT SCANNING
Needs the camera and a printed receipt. Text recognition runs on the device with Apple's Vision framework, and the photo is not saved or uploaded. When the shop's name is not enough to suggest a category, the app may search Apple Maps for the shop's printed name and address. It does not request the device's location.

ICLOUD BACKUP
Optional. When iCloud Drive is available, the app saves an encrypted backup of transactions, recurring rules and trips in the user's own iCloud container. The app works fully without iCloud.

NETWORK USE
Besides Apple services, the app downloads text and images for its feature guide from assets.finance.gabrielerizzo.dev. No financial data is sent.

DELETING DATA
Settings > Delete All Data, confirmed with the PIN.

The app is available in English and Italian.
```
