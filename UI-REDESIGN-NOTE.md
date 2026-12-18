# Promemoria: rifare l'interfaccia da zero (richiesta di Marco, per dopo)

Parole sue: «Ripensa da zero l'interfaccia, usa una pipeline strutturata per pensarla e
progettarla. È uguale a tutte le app AI cazzo, questa roba vibecodata è tutta uguale.
Dai un prompt serio al tuo bro della UI UX perché faccia una roba a modo.»

Cosa non va (diagnosi da tenere presente): la schermata è la solita sequenza
"campi in colonna + bottone + lista di carte" di qualunque app generata, con un tema
scuro e un accento colorato. Non c'è un'idea di prodotto né una gerarchia pensata
per il compito ("trovare il posto più economico dove andare").

Come rifarlo:
1. Passare prima dal mandato di `uiux` (Studio UI/UX) e `grafica` (Dio della grafica):
   brief con contesto (chi: viaggiatore italiano low-cost da casa; job: "dimmi dove
   andare spendendo poco"; piattaforma Android), audit dell'attuale con screenshot,
   flussi, wireframe, token, mockup ad alta fedeltà 390x844, poi specifiche.
2. Idea portante da trovare, non da assumere: il risultato è una classifica di città
   per prezzo (la prima è "la scelta più economica"), non un modulo da compilare.
   Possibili direzioni: mappa/globo con i prezzi; una "carta del luogo più economico"
   in cima e le altre sotto; ricerca ridotta a una frase.
3. Cose già decise da Marco da rispettare: palette da viaggio (no rosso/nero),
   italiano/inglese con lingua di sistema o scelta, niente frecce emoji, niente
   ALL CAPS decorativi, "Mi sento ricco" al posto del budget, dettaglio viaggio
   con pulsanti di acquisto, data iniziale -> finale +4 giorni.
4. Tutto verificato: contrasti in Python, target >= 48dp, stati (vuoto, carico,
   errore), testo al 200%, screenshot ispezionati.
