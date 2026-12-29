# Beslutninger, hypoteser og antagelser

## Problemstilling

Hvordan påvirker forskellige indeksstrategier og datafordelinger svartiden for forespørgsler i PostgreSQL, og hvad betyder indeksene for pladsforbrug og tiden det tager at indsætte nye produkter?

Herunder vil jeg undersøge forskellene mellem populære og sjældne kategorier samt betydningen af kolonnerækkefølgen i sammensatte indeks. Derudover ser jeg på, hvordan indeksenes størrelse og påvirkning af indsættelser spiller ind på valget af indeksstrategi.

## Hypoteser

Inden jeg gik i gang med målingerne, havde jeg følgende forventninger:

- **H1:** Uden et ekstra indeks vil PostgreSQL gennemgå hele tabellen med Seq Scan. Derfor vil antallet af buffers være det samme for både en populær og en sjælden kategori.
- **H2:** Et simpelt indeks på `category_id` vil især hjælpe ved søgning efter den sjældne kategori. Ved den populære kategori forventer jeg ikke den samme forbedring, fordi en stor del af tabellen stadig skal læses.
- **H3:** Et sammensat indeks på `(category_id, price)` vil gøre det hurtigere at finde de 20 billigste produkter, fordi produkterne allerede er sorteret efter pris inden for hver kategori.
- **H4:** Rækkefølgen af kolonnerne i et sammensat indeks har betydning. Jeg forventer derfor, at `(price, category_id)` vil være mindre effektivt end `(category_id, price)` ved søgning efter den sjældne kategori.
- **H5:** Datafordelingen har betydning for resultaterne. På en tabel med en jævn fordeling forventer jeg derfor mindre forskel mellem kategorierne.
- **H6:** Indeks bruger ekstra plads og gør indsættelser langsommere. Jeg forventer også, at de sammensatte indeks har en større omkostning end det simple indeks.

Resultaterne og vurderingen af hypoteserne findes i `docs/results.md`.

## Hvordan hypoteserne testes

| Hypotese | Hvad der undersøges                                                                                           |
|---|---------------------------------------------------------------------------------------------------------------|
| H1 | Om alle forespørgsler uden ekstra indeks bruger Seq Scan og samme antal buffers.                              |
| H2 | Om kategori 101 får færre buffers med S1, mens kategori 1 stadig kræver næsten samme arbejde som uden indeks. |
| H3 | Om S2 kan finde de 20 billigste med få buffers for både kategori 1 og 101.                                    |
| H4 | Om S3 bruger flere buffers end S2 ved søgning efter kategori 101.                                             |
| H5 | Om forskellen mellem kategorierne bliver mindre på den jævnt fordelte tabel.                                  |
| H6 | Om indeksene bruger mere plads og gør indsættelser langsommere.                                               |

## Valg i projektet

- **Skæv og jævn datafordeling:** Jeg har valgt at bruge to tabeller med 1 mio. produkter hver. Den ene har en skæv fordeling, mens den anden har en mere jævn fordeling. På den måde kan jeg undersøge, om forskellene skyldes datafordelingen eller blot antallet af produkter.

- **Kategori 1 og 101:** Jeg har valgt at teste den mest populære kategori, som indeholder 45 % af produkterne, og den sjældne kategori, som kun indeholder 100 produkter. De viser to meget forskellige situationer. Kategori 4 indeholder også en del produkter, men er ikke med i målingerne, da jeg har valgt at holde antallet af tests nede.

- **Tre forespørgsler:** Jeg har valgt tre forskellige forespørgsler. `q1` henter alle produkter i en kategori, `q2` finder de 20 billigste produkter, og `q3` finder produkter inden for et bestemt prisinterval. Det gør det muligt at se, hvordan indeksene fungerer ved forskellige typer opslag.

- **Fire indeksstrategier:** Jeg sammenligner S0 uden ekstra indeks, S1 med et simpelt indeks på `category_id` og to sammensatte indeks: S2 `(category_id, price)` og S3 `(price, category_id)`. Jeg bruger kun ét ekstra indeks ad gangen, så det er lettere at se, hvilken forskel det enkelte indeks gør.

- **Execution plans og benchmark:** Jeg bruger `measure` til at gemme de fulde execution plans og `bench` til at samle resultaterne i tabeller. På den måde kan jeg både se, hvordan PostgreSQL udfører forespørgslerne, og sammenligne resultaterne på tværs af strategierne.

- **Målinger i SQL:** Selve benchmarken er lavet i `queries/bench.sql`. Her bruger jeg `EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)` til at hente oplysninger om forespørgslerne. Medianen beregnes med `percentile_cont`, så jeg ikke selv skal aflæse og beregne resultaterne.

- **Fem målinger og en opvarmningskørsel:** Jeg har valgt at udføre en opvarmningskørsel og derefter fem målinger. Medianen bruges til sammenligning, da enkelte målinger kan være påvirket af udsving. Jeg ser også på antallet af buffers, da det giver et billede af, hvor meget arbejde PostgreSQL udfører.

- **Opdatering af statistik:** Jeg kører `VACUUM ANALYZE` efter ændringer af indeksene, så PostgreSQL har opdateret statistik, når forespørgslerne bliver testet.

- **Indsættelsestest:** Jeg måler, hvor lang tid det tager at indsætte 100.000 produkter med de forskellige indeksstrategier. Indsættelsen foregår i en transaktion, som rulles tilbage bagefter, så testdataene ikke bliver ændret.

## Antagelser

- Testdataene er genererede og kan genskabes med `setseed(0.42)`.
- Kategori 1 indeholder omkring 45 % af produkterne, kategori 4 omkring 8 %, og kategori 101 indeholder præcis 100 produkter.
- Jeg kører PostgreSQL i Docker Desktop på en Mac. Derfor skal svartiderne primært bruges til at sammenligne de forskellige strategier og ikke som et udtryk for, hvor hurtigt de vil være på alle maskiner.
- Tabellen fylder omkring 135 MB, mens PostgreSQLs `shared_buffers` er sat til 128 MB. Derfor kan en forespørgsel både ramme data, der allerede er i cache, og data, der skal læses fra disk.

## Afgrænsning

- Jeg undersøger kun B-tree-indekser. Andre typer som Hash, GIN og BRIN samt partielle og dækkende indeks er ikke en del af projektet.
- Jeg tester kun de tre udvalgte forespørgsler og de to kategorier.
- Målingerne udføres med én bruger på én maskine. Jeg undersøger derfor ikke, hvordan samtidige læsninger og indsættelser påvirker resultaterne.
- Jeg sammenligner ikke PostgreSQL med andre databaser eller versioner.
- Jeg undersøger ikke, hvordan forældet statistik påvirker planlæggerens valg af execution plan.