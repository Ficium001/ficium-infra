# 0010 — An on-premise bank keeps its clients' data; the portal stays with Ficium

- Status: Proposed (built and tested; not live)
- Date: 2026-12-24
- Asked for by: KJ, "client may have oracle database or postgre, etc. Only the bank data should
  stay there not ficium. talks to portal api"
- Supersedes: what [0001](0001-cell-per-bank.md) says about on-prem ("a cell in the bank's data
  centre", "the bank's own [database] for on-prem"). The rest of 0001 holds: Ficium runs every
  bank's cell.

## Context

0001 made on-premise a whole cell at the bank: our API, our worker and our database in its data
centre. Three things are wrong with that:

- It runs on PostgreSQL only. The portal's rules live in about 200 Postgres functions and its row
  security. Banks have Oracle or SQL Server.
- It puts the whole product, its secrets and other people's updates into every such bank. Each one
  becomes a version to support, and a copy of our code that we no longer control.
- It is more than a bank asks for. The question is where its clients' data is, not where the
  portal runs.

Options considered:

1. A whole cell at the bank (0001).
2. The portal's database on every kind of database. Months of work, then every rule twice.
3. The portal API reads the bank's database directly. Needs a way in through the bank's firewall,
   and its database password at Ficium.
4. The browser reads from a server inside the bank. Works only from inside the bank's network, and
   leaves no way in for what a client sends or accepts.
5. A small program at the bank that calls out to the portal API, and references at Ficium.

## Decision

Option 5. One portal and one portal API for every bank. An on-premise bank runs Ficium's
**connector** beside its own Oracle, PostgreSQL, SQL Server or MySQL database.

| Only in the bank's database | At Ficium |
|---|---|
| Who a client is: name, contacts, birth date, ID number | A reference, `[[bank:client:<id>:full_name]]` |
| Every document: what clients send, letters, contracts, signed copies | A path and a check sum |
| What staff write *about* a client: notes, reasons, tasks, credit references and conditions, core banking references | A reference |
| Who opened which client, and when | The bank's staff and set-up, letter templates |
| A copy of each deal for its own reports | Requests, offers, deal numbers, amounts, stages, dates, signing evidence |

What is written *to* a client (chat, why a document was sent back, the signing emails) passes
through Ficium, because that is how it reaches them. A client's own Ficium account stays with
Ficium.

```
a client accepts   Ficium stores references; the client goes to the bank, sealed
the connector      asks for work over HTTPS, stores it, says so; Ficium deletes its sealed copy
staff open a page  the API answers with references, asks the connector once, puts the values in
```

How it is kept safe:

- **Nothing opens at the bank.** The connector calls Ficium. No port, no VPN, no password at Ficium.
- **Ficium cannot open what waits.** It is sealed with a key made on the bank's machine (HPKE,
  RFC 9180). An answer is sealed for a key made for that one question.
- **Both sides sign** (Ed25519). The connector does only what Ficium signed, out of a short list:
  add or fill in rows, read rows, keep a file, read a file. No query ever travels.
- **Two people at the bank** connect it. The second compares the fingerprint of its keys.
- **The database refuses mistakes.** In an on-premise bank's rows, Postgres accepts references only
  (`institution.only_references`, portal-api db/130).
- **The bank has its own log and its own brake**: who saw which client, and how many clients may
  leave in an hour.

While the bank's database cannot be reached, pages open with a notice, what is new waits sealed,
the bank's systems get a 503 to try again, and its administrators get an email after 15 minutes.

A bank is on-premise from the start. Once it has clients the choice is locked, both ways.

## Consequences

- One product. A new feature works for on-premise banks the day it is released; SaaS banks notice
  nothing.
- The kind of database is a detail of the connector. It is tested on Oracle 18 and 23, PostgreSQL
  14 and 17, SQL Server 2019 and 2022, MySQL 8.4 and MariaDB 11 on every change.
- Client data still **passes through** the memory of Ficium's API, and is in the emails that ask a
  client to sign. It is not stored there. A bank that forbids even that needs option 4 on top.
- Client details depend on the bank's machine and network. While they are down, clients cannot open
  or sign documents either.
- Each page with client details costs one question to the bank.
- Backups, retention and erasure of client data are the bank's own. A client who asks to be
  forgotten has to be forgotten in both places.
- If the bank loses its key file, what had not been delivered yet can be opened by nobody.
- When an on-premise bank wins, what the client had shown to all banks on that request is deleted at
  Ficium, so the banks that lost see its reference number instead of a name in their old chats.
- The connector is a product we release and support: a version number, an image, and older versions
  that must go on working.
- **Not built**: moving a SaaS bank that already has clients, and the self-hosted stack in this
  repository, which no longer has a purpose for on-premise.

## Bringing a bank live

1. `CONNECTOR_SIGNING_KEY` is set for portal-api (once), and the image is published
   (`connector-v1.0.0` tag in ficium-portal-api).
2. Portal admin: *Make it on-premise* on the bank's page, or the third choice on its application.
   Two of our admins.
3. The bank's IT follows the guide, `<portal API>/v1/docs/on-premise`.
4. Two of the bank's administrators connect it: Setup > On-premise, then Approvals.
5. Portal admin shows "Connected". The bank can bid.
