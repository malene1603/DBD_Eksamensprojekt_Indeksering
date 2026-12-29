# Indeksering i PostgreSQL: Hvorfor er den populære kategori langsom?

I projektet undersøger jeg, hvordan forskellige indeksstrategier og datafordelinger påvirker forespørgsler i PostgreSQL. Jeg ser både på, hvor hurtigt forespørgslerne bliver udført, hvordan PostgreSQL vælger at hente data, og hvad indeksene betyder for pladsforbrug og indsættelse af nye produkter.

Jeg tager udgangspunkt i en simpel webshop med 1 mio. produkter fordelt på 101 kategorier. I den ene tabel er dataene skævt fordelt, så kategori 1 indeholder 45 % af produkterne, mens kategori 101 kun indeholder 100 produkter. Jeg bruger også en tabel med en mere jævn fordeling for at undersøge, hvilken betydning datafordelingen har for resultaterne.

## Hovedresultater

| Test | Resultat |
|---|---|
| Uden ekstra indeks | PostgreSQL bruger Seq Scan og 17.241 buffers uanset kategori. |
| Simpelt indeks `(category_id)`, sjælden kategori | Tiden falder fra ca. 30 ms til 0,02 ms med 103 buffers. |
| Simpelt indeks, populær kategori | Ingen reel forbedring. Ca. 62 ms uden indeks mod 64 ms med indeks. |
| Sammensat indeks `(category_id, price)` | Finder de 20 billigste på 0,01 ms med kun 23 buffers for begge kategorier. |
| Omvendt rækkefølge `(price, category_id)` | Bruger 792 buffers mod 23 for den sjældne kategori. |
| Jævn datafordeling | Kategorierne får næsten samme resultat på ca. 4 ms. |
| Indeksstørrelse og indsættelser | Det simple indeks fylder 6,7 MB, mens de sammensatte fylder 30 MB. Indsættelser bliver 30-110 % langsommere. |

De mere detaljerede resultater og eksekveringsplaner findes i `docs/results.md`. Mine hypoteser, valg og antagelser er beskrevet i `docs/decisions.md`.

## Start projektet

Projektet kræver Docker med Docker Compose. Alle kommandoer køres fra projektets rodmappe.

Start databasen:

    docker compose up -d --wait postgres

Nulstil databasen og opret testdata:

    docker compose exec -T postgres bash /marketplace/run.sh reset

Kontrollér, at dataene er oprettet korrekt:

    docker compose exec -T postgres bash /marketplace/run.sh check

Databasen hedder `shop`, og både brugernavn og adgangskode er `shop`.

Kommandoerne køres inde i Docker-containeren, så det er ikke nødvendigt at have PostgreSQL installeret lokalt.

`reset` nulstiller skemaet `marketplace` og opretter begge tabeller med 1 mio. produkter hver. Det tager typisk 20-60 sekunder.

`check` kontrollerer, at dataene er oprettet som forventet, og skal gerne ende med tre `PASS`.

## Kommandoer

Alle kommandoer køres med følgende format:

    docker compose exec -T postgres bash /marketplace/run.sh <kommando>

| Kommando | Beskrivelse |
|---|---|
| `reset` | Nulstiller skemaet og opretter testdata igen. |
| `check` | Kontrollerer, at dataene er som forventet. |
| `distribution` | Viser fordelingen af produkter og PostgreSQLs statistik. |
| `strategy S0`, `S1`, `S2` eller `S3` | Skifter indeksstrategi og viser indeksstørrelser. |
| `measure <query> <kategori> [tabel]` | Måler en forespørgsel og gemmer fem execution plans efter en opvarmningskørsel. |
| `bench [tabel]` | Tester forespørgslerne og viser median, tidsinterval, scan-type, rækker og buffers. |
| `inserts` | Måler tiden for at indsætte 100.000 produkter med de aktive indeks. |

De tre forespørgsler er:

- `q1_category`
- `q2_top20`
- `q3_price_range`

Der testes med kategori 1 (45 % af produkterne) og kategori 101 (100 produkter).

Tabellerne er `products` med den skæve fordeling og `products_uniform` med den jævne fordeling.

## Genskab målingerne

Eksempel på, hvordan målingerne for S0 og S1 kan køres og gemmes:

    docker compose exec -T postgres bash /marketplace/run.sh strategy S0 > /dev/null
    docker compose exec -T postgres bash /marketplace/run.sh bench products > docs/bench-s0.txt

    docker compose exec -T postgres bash /marketplace/run.sh strategy S1 > docs/sizes-s1.txt
    docker compose exec -T postgres bash /marketplace/run.sh bench products > docs/bench-s1.txt
    docker compose exec -T postgres bash /marketplace/run.sh measure q1_category 101 > docs/s1-q1-cat101.txt

Gentag fremgangsmåden for S2 og S3.

For at teste den jævne datafordeling køres `bench products_uniform`. Indsættelsestiden måles med `inserts` for hver indeksstrategi.

PostgreSQLs statistik bygger på stikprøver, så der kan være mindre forskelle i målinger og execution plans fra gang til gang. De gemte resultater findes i `docs/`, hvor `results.md` også beskriver dem nærmere.

## Projektets filer

| Fil eller mappe | Indhold |
|---|---|
| `compose.yaml` | PostgreSQL 17 i Docker. Projektmappen monteres som `/marketplace`. |
| `run.sh` | Script til at køre projektets kommandoer. |
| `database/setup.sql` | Opretter databasen og testdataene. |
| `queries/` | Indeholder forespørgslerne samt scripts til benchmark og indsættelsestest. |
| `indexes/` | Indeholder de tre indeksstrategier. |
| `docs/` | Indeholder gemte execution plans, resultater og dokumentation. |

## Begrænsninger

Målingerne er udført på én maskine i en Docker-VM, så tiderne skal primært bruges til at sammenligne strategierne med hinanden. Der testes med genererede data, én bruger, fem målinger pr. benchmark og kun B-tree-indeks.