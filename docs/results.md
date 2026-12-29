# Resultater

Her samles resultaterne fra de forskellige tests i projektet. Målingerne til testene er gemt i `docs/` og viser, hvordan de forskellige indeksstrategier påvirker forespørgslerne i PostgreSQL.

Formålet er at sammenligne svartider, scanningstyper og antal buffers. Jeg ser også på forskellen mellem skævt og jævnt fordelte data samt på indeksenes størrelse og betydning for indsættelse.

## Sådan læses resultaterne

Hver `bench-*.txt` indeholder resultaterne fra tre forespørgsler (`q1`, `q2` og `q3`) med både kategori 1 og kategori 101. Kategori 1 er den populære kategori med ca. 45 % af produkterne, mens kategori 101 kun indeholder 100 produkter.

Hver måling er udført fem gange efter én opvarmningskørsel.

| Kolonne | Betydning |
|---|---|
| `median_ms` | Medianen af de fem kørsler. |
| `min_ms`, `max_ms` | Den hurtigste og langsomste kørsel. |
| `scan` | Den scanningstype PostgreSQL bruger til at finde rækkerne. |
| `est_rows` / `actual_rows` | PostgreSQLs forventede antal rækker sammenlignet med det faktiske antal. |
| `buffers` | Antallet af 8 KB-sider, som forespørgslen har brugt. |

## 1. Datafordelingen

*Data kan findes i `distribution.txt`.*

| Kategori | Produkter | Andel |
|---|---:|---:|
| 1 | 450.166 | 45,0 % |
| 2 | 149.687 | 15,0 % |
| 3 | 99.399 | 9,9 % |
| 4 | 79.497 | 7,9 % |
| 101 | 100 | 0,01 % |

Dataene er fordelt meget forskelligt mellem kategorierne. Kategori 1 indeholder næsten halvdelen af alle produkter, mens kategori 101 kun indeholder 100 produkter.

PostgreSQL gemmer statistik om datafordelingen, som bruges til at vælge den bedste måde at udføre en forespørgsel på. Kategori 1-4 er blandt de mest almindelige værdier i statistikken, men kategori 101 er ikke med på listen.

Det betyder, at PostgreSQL ikke har samme kendskab til den sjældne kategori, og derfor kan være nødt til at gætte på, hvor mange rækker forespørgslen vil finde.

## 2. Uden indeks (S0)

*Data kan fines i `bench-s0.txt`, `baseline-q2-cat1.txt` og `baseline-q2-cat101.txt`.*

| Forespørgsel | Kategori 1 | Kategori 101 |
|---|---:|---:|
| q1 hele kategorien | 61,9 ms | 29,7 ms |
| q2 de 20 billigste | 72,2 ms | 33,0 ms |
| q3 prisinterval | 53,9 ms | 52,2 ms |

Uden indeks bruger alle seks målinger `Seq Scan` og 17.241 buffers. Så PostgreSQL gennemgår hele tabellen, uanset om der søges efter en kategori med 450.166 produkter eller en kategori med kun 100 produkter.

Det kaan også ses i execution plan for `q2`. Når der søges efter de 20 billigste produkter i kategori 1, gennemgår PostgreSQL alle 1.000.000 rækker. Derefter sorteres de 450.166 produkter fra kategorien, så de 20 billigste kan findes.

For kategori 101 skal PostgreSQL stadig gennemgå hele tabellen, selvom der kun er 100 produkter i kategorien. Derfor er søgningen stadig forholdsvis langsom.

## 3. Simpelt indeks (S1): `(category_id)`

*Data kan findes i `bench-s1.txt`, `s1-q1-cat1.txt` og `s1-q1-cat101.txt`.*

| Forespørgsel | Kategori 1 | Kategori 101 |
|---|---:|---:|
| q1 hele kategorien | 64,2 ms (17.622 buffers) | **0,02 ms (103 buffers)** |
| q2 de 20 billigste | 74,6 ms | **0,05 ms** |
| q3 prisinterval | 50,3 ms | **0,02 ms** |

Det simple indeks giver en stor forbedring, når der søges efter den sjældne kategori. For kategori 101 falder svartiden for `q1` fra ca. 30 ms til 0,02 ms, og antallet af buffers falder fra 17.241 til 103.

For kategori 1 er resultatet næsten uændret. Her er svartiden næsten den samme som uden indeks. Det skyldes, at kategorien indeholder så mange produkter, at PostgreSQL stadig skal hente en stor del af tabellen.

Det kan ses i execution plan for `q1` med kategori 1. PostgreSQL bruger godt nok indekset til at finde rækkerne, men ender stadig med at besøge alle 17.241 tabelsider.

Det viser, at et indeks ikke nødvendigvis gør en forespørgsel hurtigere. Hvis en stor del af tabellen skal bruges, kan det bedre betale sig at gennemgå tabellen direkte.

## 4. Sammensatte indeks og kolonnerækkefølge (S2 og S3)

*Data kan findes i `bench-s2.txt`, `bench-s3.txt` og de tilhørende execution plans.*

Her sammenlignes de to sammensatte indeks:

- S2: `(category_id, price)`
- S3: `(price, category_id)`

| Strategi | Kategori 1 | Kategori 101 |
|---|---:|---:|
| S0 uden indeks | 72,2 ms (17.241 buffers) | 33,0 ms (17.241 buffers) |
| S1 `(category_id)` | 74,6 ms (17.622 buffers) | 0,05 ms (103 buffers) |
| **S2 `(category_id, price)`** | **0,01 ms (23 buffers)** | **0,01 ms (23 buffers)** |
| S3 `(price, category_id)` | 0,01 ms (23 buffers) | 1,81 ms (792 buffers) |

**S2 `(category_id, price)`**

S2 giver det bedste resultat for begge kategorier. Det skyldes, at indekset først er sorteret efter kategori og derefter efter pris.

Når PostgreSQL søger efter de billigste produkter i en bestemt kategori, kan det derfor finde produkterne direkte i den rigtige rækkefølge. Der er ikke behov for først at gennemgå en masse rækker og derefter sortere dem.

Execution plan viser også, at PostgreSQL bruger `Index Scan` sammen med `Limit`. Den kan nøjes med at finde de første 20 produkter og derefter stoppe. Det kræver kun 23 buffers for begge kategorier.

**S3 `(price, category_id)`**

S3 har de samme kolonner som S2, men i omvendt rækkefølge. Det gør en forskel for kategori 101.

Her bruger PostgreSQL 792 buffers mod kun 23 med S2. Det skyldes, at indekset først er sorteret efter pris. PostgreSQL skal derfor gennemgå mere, før den finder 20 produkter, der også passer til kategorien.

For kategori 1 er forskellen ikke den samme, fordi der er så mange produkter i kategorien, at PostgreSQL hurtigt finder 20, der passer.

Resultaterne viser, at rækkefølgen af kolonnerne i et sammensat indeks har stor betydning. Det er ikke nok bare at have de rigtige kolonner med. De skal også stå i en rækkefølge, der passer til forespørgslerne.

**De øvrige forespørgsler**

For `q1`, hvor alle produkter i kategorien skal hentes, er der stadig ikke nogen stor forbedring for kategori 1. Det skyldes, at der skal hentes 450.166 produkter, og det arbejde kan et indeks ikke fjerne.

For `q3`, hvor der søges efter produkter inden for et bestemt prisinterval, hjælper de sammensatte indeks også. For kategori 1 falder svartiden fra 53,9 ms uden indeks til 9,5 ms med S2 og 16,2 ms med S3.

## 5. Skæv og jævn datafordeling

*Data kan findes i `bench-s0-uniform.txt`, `bench-s1-uniform.txt`, `bench-s0.txt` og `bench-s1.txt`.*

For at undersøge om datafordelingen har betydning, har jeg også testet en tabel, hvor produkterne er fordelt mere jævnt mellem kategorierne.

| q1 med S1 `(category_id)` | Kategori 1 | Kategori 101 |
|---|---:|---:|
| Skæv datafordeling | 64,2 ms (17.622 buffers) | 0,02 ms (103 buffers) |
| Jævn datafordeling | 4,0 ms (9.911 buffers) | 3,6 ms (9.912 buffers) |

På den jævne tabel indeholder hver kategori ca. 9.900 produkter. Her er svartiderne næsten ens for kategori 1 og 101.

Det er anderledes på den skæve tabel, hvor indekset giver en stor forbedring for den sjældne kategori, men næsten ingen forbedring for den populære kategori.

Resultaterne viser derfor, at datafordelingen har stor betydning for, hvor meget et indeks hjælper. Det er ikke kun antallet af produkter i tabellen, der betyder noget, men også hvordan produkterne er fordelt.

En anden interessant observation er, at forespørgslen på den jævne tabel stadig bruger omkring 9.900 buffers. Selvom hver kategori kun indeholder omkring 1 % af produkterne, skal PostgreSQL altså stadig besøge mange sider i tabellen.

## 6. PostgreSQLs estimater

I execution plans kan man se forskellen på, hvor mange rækker PostgreSQL forventer at finde (`est_rows`), og hvor mange den faktisk finder (`actual_rows`).

For kategori 101 er der kun 100 produkter, men PostgreSQL forventer et andet antal:

| Strategi | Estimerede rækker |
|---|---:|
| S0 og S1 | 233 |
| S2 | 100 |
| S3 | 167 |

Det hænger blandt andet sammen med, at kategori 101 ikke er blandt de mest almindelige kategorier i PostgreSQLs statistik.

På den jævne tabel er estimatet mere præcist. Her forventer PostgreSQL 9.860 rækker, hvor der faktisk er 9.900.

Det viser, at PostgreSQL bruger statistikken til at vurdere, hvor mange rækker en forespørgsel finder, men at estimaterne ikke altid rammer helt præcist.

## 7. Indeksstørrelse og indsættelser

*Data kan findes i `sizes-s1.txt` til `sizes-s3.txt` og `inserts-s0.txt` til `inserts-s3.txt`.*

Indeksene har ikke kun betydning for forespørgslerne. De fylder også ekstra i databasen og gør det langsommere at indsætte nye produkter.

| Strategi | Indeksstørrelse | Indsættelse af 100.000 rækker | Forskel fra S0 |
|---|---:|---:|---:|
| S0 uden indeks | - | 491 ms | - |
| S1 `(category_id)` | 6,7 MB | 639 ms | +30 % |
| S2 `(category_id, price)` | 30 MB | 719 ms | +46 % |
| S3 `(price, category_id)` | 30 MB | 1.029 ms | +110 % |

Produkttabellen fylder 135 MB, mens primærnøglen fylder 21 MB.

De sammensatte indeks fylder 30 MB hver, hvilket er en del mere end det simple indeks på 6,7 MB. Det skyldes, at de også indeholder pris-kolonnen.

Målingerne viser, at indsættelser tager længere tid, når der er flere indeks, fordi de også skal opdateres, hver gang der indsættes nye produkter.

S3 har den længste indsættelsestid med en stigning på 110 % i forhold til S0. Der var dog en del forskel på målingerne, især for S2 og S3, så tallene skal ses som en indikation.

En mulig forklaring på, at S3 tager længere tid, er, at priserne er tilfældigt fordelt, så nye produkter skal placeres forskellige steder i indekset. Det har jeg dog ikke undersøgt nærmere.

## 8. Valg af indeksstrategi

Hvis jeg skulle vælge en indeksstrategi til en webshop med forespørgsler som `q2`, ville jeg vælge S2 `(category_id, price)`.

Det giver de bedste resultater for både den populære og den sjældne kategori. Begge forespørgsler bruger kun 23 buffers, og PostgreSQL kan finde de 20 billigste produkter uden først at sortere resultaterne.

S2 hjælper også ved søgning efter hele kategorier, når kategorien er sjælden, og ved forespørgsler med et prisinterval.

Det simple indeks S1 giver ikke længere nogen ekstra fordel, hvis S2 allerede er oprettet, da S2 også kan bruges til søgninger på `category_id` alene.

S3 giver ikke nogen fordel frem for S2 i de testede forespørgsler. Det bruger flere buffers ved søgning efter den sjældne kategori og har samtidig den højeste indsættelsestid.

S2 er dog også større og gør indsættelser langsommere end S1. Valget afhænger derfor af, hvilke forespørgsler der er vigtigst, og hvor meget der skal indsættes i tabellen.

## 9. Vurdering af hypoteserne

| Hypotese | Resultat | Vurdering |
|---|---|---|
| H1: Uden ekstra indeks gennemgår PostgreSQL hele tabellen. | Alle seks målinger bruger Seq Scan og 17.241 buffers. | Understøttet |
| H2: Et simpelt indeks hjælper især ved søgning efter sjældne kategorier. | Kategori 101 forbedres fra ca. 30 ms til 0,02 ms, mens kategori 1 næsten er uændret. | Understøttet |
| H3: `(category_id, price)` gør det hurtigere at finde de 20 billigste produkter. | Begge kategorier bruger 23 buffers og har en svartid på ca. 0,01 ms. | Understøttet |
| H4: Kolonnerækkefølgen har betydning for sammensatte indeks. | S3 bruger 792 buffers mod S2's 23 ved kategori 101. | Understøttet |
| H5: En jævn datafordeling giver mindre forskel mellem kategorierne. | Begge kategorier har en svartid på omkring 4 ms med S1. | Understøttet |
| H6: Indeks bruger ekstra plads og gør indsættelser langsommere. | Alle indeks øger pladsforbruget og indsættelsestiden. S3 har den største stigning. | Delvist understøttet |

De fleste hypoteser er understøttet af resultaterne. H6 er kun delvist understøttet, da indsættelsestiderne varierer en del mellem kørslerne, og forskellen mellem S1 og S2 ikke er lige så stor som forventet.

## 10. Begrænsninger

Der er nogle begrænsninger ved målingerne, som er vigtige at have med i vurderingen:

- Alle målinger er udført på én maskine via Docker. Svartiderne kan derfor ikke nødvendigvis overføres direkte til et produktionsmiljø.
- Der er kun testet med én bruger ad gangen. Samtidige læsninger og indsættelser er ikke undersøgt.
- Hver måling er udført fem gange. Små forskelle i svartider kan derfor skyldes variation mellem kørslerne.
- Projektet undersøger kun B-tree-indeks. Andre typer indeks er ikke en del af undersøgelsen.
- Dataene er genereret til projektet og afspejler ikke nødvendigvis fordelingen i en rigtig webshop.
- PostgreSQLs statistik bygger på stikprøver, og estimaterne kan derfor variere, hvis målingerne køres igen.