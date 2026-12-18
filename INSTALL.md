# Come provarla (in parole semplici)

L'app si chiama **tripscout** e fa una cosa sola: ti dice dove andare e quando,
scegliendo insieme il volo, il letto e il costo per arrivare in aeroporto, perché
è il totale che conta, non il volo più economico.

## Installarla sul telefono

1. Passa il file `dist/tripscout-0.1.0.apk` sul telefono (cavo, WhatsApp a te
   stesso, Drive — come preferisci).
2. Aprilo dal telefono. Android chiederà di autorizzare l'installazione da
   "questa sorgente": è normale per le app che non passano dal Play Store.
3. Una volta installata, l'icona è quella blu notte con l'aereo di carta bianco/teal e i tre puntini sabbia.

## Usarla

1. **leaving from**: scrivi il paese da cui parti, anche solo il nome
   ("Prato", "Agerola", "Lugo di Romagna"). L'app trova da sola gli aeroporti
   vicini e quanto costa arrivarci.
2. **when**: le due date sono la finestra in cui puoi partire; lo slider sono le
   notti che vuoi stare via.
3. **sleep in**: scegli che tipo di letto vuoi. "any" va bene quasi sempre.
4. **budget**: facoltativo. Se lo metti, l'app butta via tutto ciò che lo supera.
5. **find the trip**: parte la ricerca. Ci mette da 25 secondi a un minuto e
   mezzo, a seconda di quante città riesce a prezzare.

Esce una carta per città, con il totale e la scomposizione:

```
volo + letto + arrivo in aeroporto + aeroporto→città = totale
```

Sotto ogni carta ci sono i bottoni per prenotare: il volo (Google Flights), il
letto (Booking, Hostelworld o Airbnb a seconda del tipo), e le indicazioni per
arrivare in aeroporto e per andare dall'aeroporto in centro.

## Cose da sapere (i limiti veri)

- **I voli vengono da due posti**: Ryanair (andata e ritorno, tutte le destinazioni
  che serve) e **Google Flights**, che conosce tutte le compagnie. Google però,
  senza Javascript, risponde solo sulle tratte singole: quindi da lì arriva il
  controllo di mercato ("Wizz vola PSA→BUD da 19 €") e i viaggi dagli aeroporti
  che Ryanair non serve (Firenze), montati con **due biglietti di sola andata** —
  e la carta lo scrive, perché due biglietti separati non sono un unico volo.
- **Ryanair resta l'unica compagnia "completa".**
  Firenze non è una sua base, quindi da Prato i voli partono da Pisa o Bologna.
  Wizz Air, easyJet e Transavia sono state provate: le loro pagine non
  rispondono più a un programma (404 e Cloudflare), non è una cosa che si
  aggiusta in una notte.
- **Gli appartamenti si trovano con Google Hotels** (modalità case vacanza). Airbnb,
  Booking e Hostelworld sono state provate: Airbnb tiene i risultati dietro una
  chiamata con un codice che cambia a ogni aggiornamento del sito, Booking
  risponde con una pagina di attesa, Hostelworld ha cambiato indirizzi. Non è
  roba che si aggiusta in una sera.
- **Gli hotel vengono da Google Hotels** e valgono **solo se la citazione riporta
  le date che hai chiesto**. Se Google risponde con un prezzo di un'altra notte,
  l'app lo butta invece di usarlo: un 19 € di una notte su una richiesta di
  quattro giorni sarebbe un errore del 400%.
- **I prezzi sono quelli di adesso**, non una prenotazione. Il totale serve a
  scegliere la città e le date; i bottoni servono a comprare.
- **Il costo "arrivo in aeroporto" è una stima** (treno o bus, in base ai km).
  Il numero vero lo vedi su Trenitalia o Flixbus.
- Se Google inizia a rispondere con pagine vuote, l'app lo capisce, riprova e
  poi si ferma scrivendo "Google Hotels throttled these requests — try again in
  a minute". Non è un guasto: è Google che ha visto troppe richieste dallo stesso
  indirizzo. Si aspetta un minuto e si riprova. Meglio un errore onesto di una
  classifica inventata.

## Come ricostruirla

```bash
flutter pub get
flutter test          # 17 test
flutter build apk --release --target-platform android-arm64
```

Il file esce in `build/app/outputs/flutter-apk/app-release.apk`.
