# Working on this sample

- Keep ordinary catalog CRUD Rails-native. Do not introduce ceremonial repository/use case abstractions there.
- Keep lending decisions deterministic; domain never reaches Rails, database, wall clock, or publisher. Return a new state and event as data.
- Expected business failures are dry-monads Result; unexpected defects raise. Never return HTTP data from the domain.
- Do not change persisted state through CRUD attributes. Serialize competing commands and persist state/audit/outbox in one transaction; publish only from the dispatcher after commit.
- Keep negative typecheck fixtures isolated. Record evidence rather than asserting unexecuted results.
- Run `bin/rails test`, `bundle exec steep check --jobs 1`, both experiment scripts, the Result discard lint, the shared checkout cases, and the Ruby/F# change experiments when Ruby/Postgres are available. See README for setup.
