# sbrava · roadmap

Feature di Strava replicate in ordine di priorità. `[x]` = presente nella v0.1.

## P0 · Registrare bene (fondamenta)
- [x] Registrazione GPS corsa / camminata / escursione / bici
- [x] Smoothing GPS: filtro di Kalman, scarto outlier e salti impossibili, velocità Doppler
- [x] Avvio automatico quando cambia la velocità (veto per auto/treno), con conferma
- [x] Fermarsi non interrompe la registrazione; chiusura dopo N min da fermo (default 15, configurabile), taglio della coda da fermo
- [x] Auto-pausa solo per le statistiche (tempo in movimento vs tempo totale)
- [x] Live Activity + Dynamic Island
- [x] Dislivello col barometro
- [x] Parziali al km con vibrazione
- [x] Salvataggio anti-crash (journal ogni 15 s, ripristino all'avvio)
- [x] Mappe OSM (MapLibre + OpenFreeMap), 4 stili cartoon
- [x] Avviso vocale a ogni km (passo, tempo, battito), avviso 2 min prima della chiusura automatica
- [x] Map matching su strade e sentieri OSM (Valhalla su Dokploy) + ripartizione terreno asfalto/sterrato/sentiero
- [x] Fascia cardio Bluetooth (associazione, riconnessione automatica, grafico)
- [ ] Sensori bici: cadenza, velocità, potenza
- [x] Export in Salute: allenamento, percorso, distanza, calorie, battito
- [ ] App Apple Watch
- [x] Import/export GPX (con battito)
- [ ] Import/export FIT

## P1 · Analisi personale
- [x] Dettaglio attività: mappa, statistiche, parziali, altimetria
- [x] Record personali base (corsa più lunga, passo migliore)
- [x] Calorie stimate (MET + peso)
- [ ] Best effort: 400 m, 1 km, 1 miglio, 5k, 10k, mezza, maratona
- [ ] Zone cardio e di passo, Relative Effort
- [ ] Calendario, totali settimanali/mensili/annuali, grafici di tendenza
- [ ] Fitness & Freshness (CTL/ATL/TSB)
- [ ] Attrezzatura: chilometraggio delle scarpe e delle bici
- [ ] Modifica attività: ritaglio, privacy zone (nasconde inizio/fine vicino a casa)

## P2 · Social (serve un backend)
- [ ] Account, profilo, follow
- [ ] Feed attività degli amici, kudos, commenti
- [ ] Foto nelle attività
- [ ] Attività di gruppo (chi era con te)
- [ ] Club

## P3 · Segmenti e competizione
- [ ] Segmenti creati dagli utenti, classifiche, KOM/QOM, Local Legend
- [ ] Live segments durante la registrazione
- [ ] Sfide mensili e badge (si aggancia al livello/streak già presenti)

## P4 · Percorsi e mappe
- [ ] Route builder su OSM (routing a piedi/bici, per esempio con GraphHopper o Valhalla self-hosted)
- [ ] Heatmap personale e globale
- [ ] Navigazione turn-by-turn sul percorso
- [ ] Mappe offline (MBTiles/PMTiles scaricati)
- [ ] Beacon: posizione live condivisa con contatti di sicurezza

## P5 · Allenamento
- [ ] Obiettivi (settimanali/annuali)
- [ ] Piani di allenamento, workout a intervalli
- [ ] Previsione tempi gara

## Decisioni aperte
- Backend: servizio proprio su Dokploy (deciso). Dettagli di stack e dominio in arrivo
- Tiles: OpenFreeMap pubblico per ora; self-host (PMTiles) prima del lancio
