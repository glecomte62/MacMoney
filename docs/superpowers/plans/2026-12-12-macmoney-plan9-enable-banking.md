# Mac Money 2026 — Plan 9 : synchronisation bancaire (Enable Banking) — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal :** relier des comptes Mac Money aux comptes bancaires (KBC, Crelan…) via l'API Enable Banking (mode
restreint gratuit : comptes de l'utilisateur seulement) et faire arriver les nouvelles opérations dans la
boîte « À valider » (même chaîne que les relevés : doublons, règles, rapprochement).

**API** (documentation lue le 2026-12-12) : base `https://api.enablebanking.com` ; JWT RS256, en-tête
`typ=JWT, alg=RS256, kid=<id d'application>`, revendications `iss=enablebanking.com`,
`aud=api.enablebanking.com`, `iat`, `exp` (≤ 24 h ; 1 h utilisée) ; `GET /application`, `GET /aspsps?country=`,
`POST /auth` (`access.valid_until`, `aspsp{name,country}`, `state`, `redirect_url`, `psu_type`) → `url` ;
retour du navigateur avec `code`, `state` (ou `error`) ; `POST /sessions {code}` → `session_id`, `accounts`
(`uid`, `account_id.iban`, `name`, `currency`), `access.valid_until` ; `DELETE /sessions/{id}` ;
`GET /accounts/{uid}/balances` ; `GET /accounts/{uid}/transactions?date_from&continuation_key&strategy`
(`entry_reference`, `transaction_amount{amount,currency}`, `credit_debit_indicator` CRDT/DBIT, `status`,
`booking_date`, `value_date`, `creditor/debtor{name}`, `remittance_information[]`).

**Décisions (2026-12-12) :**
- l'utilisateur a créé son compte Enable Banking mais pas encore l'application : assistant pas à pas dans
  l'app (création de l'application de production, clé générée par le navigateur et téléchargée en
  `<id>.pem`, adresse de retour à enregistrer, activation en liant ses comptes) ;
- clé privée importée par l'utilisateur dans le **Trousseau** (jamais en base, jamais lue par l'assistant de
  développement, jamais dans le dépôt) ; l'id d'application = nom du fichier `.pem` ; usage personnel sur son
  Mac (la documentation déconseille d'embarquer une clé dans une app distribuée : ici chaque utilisateur
  apporte la sienne) ;
- adresse de retour : `macmoney://enablebanking` (schéma déclaré par l'app, retour automatique) ; si le portail
  la refuse, n'importe quelle adresse https enregistrée (ex. `https://localhost/macmoney`) : l'utilisateur
  colle l'adresse affichée par le navigateur après l'autorisation, Mac Money en extrait le code ;
- première synchronisation : 90 jours (`strategy=longest`) ; ensuite depuis la dernière moins 3 jours ;
  opérations `BOOK` seulement ; référence = `entry_reference` ; bénéficiaire = autre partie, sinon
  communication ; tout passe par « À valider » (origine banque) ;
- consentement : alerte 14 jours avant `valid_until`, « à reconnecter » après ou sur `EXPIRED_SESSION` ;
  une banque en erreur n'empêche pas les autres ;
- banques visées : KBC/CBC et Crelan (Belgique).

**Fichiers :** `Bank/JWT.swift` (PEM PKCS#1/PKCS#8, signature RS256), `Bank/Keychain.swift`,
`Bank/EnableBankingClient.swift` (transport injectable), `Bank/BankStatement.swift` (opération → ligne
d'import), `Models.swift` (`BankLink`), `Services/BankSync.swift`, `Views/Bank/` (assistant, relier,
synchroniser), schéma d'URL (Info.plist), bouton « Synchroniser les banques », accueil.

**Règles constantes :** celles des plans précédents ; tests uniquement avec des clés générées par le test et
des réponses fictives ; jamais d'appel réseau réel dans les tests. Commit et installation sur `TESTS OK`.

### Task 1 : JWT RS256 et Trousseau (TDD) — `BankJWTTests`.
### Task 2 : client Enable Banking contre des réponses fictives (TDD) — `EnableBankingClientTests`.
### Task 3 : conversion des opérations, liens, synchronisation vers « À valider » (TDD) — `BankSyncTests`.
### Task 4 : assistant, relier un compte, synchroniser, état des liens, accueil ; fumée ; contrôle visuel.
### Task 5 : documentation, version 2.9, installation si `TESTS OK`.
