# Working on this sample

- Keep ordinary catalog CRUD Rails-native. Do not introduce ceremonial repository/use case abstractions there.
- Keep lending decisions deterministic; domain never reaches Rails, database, wall clock, or publisher. Return a new state and event as data.
- Expected business failures are dry-monads Result; unexpected defects raise. Never return HTTP data from the domain.
- Do not change persisted state through CRUD attributes. Serialize competing commands and persist state/audit on one transaction; publish only after commit.
- Keep negative typecheck fixtures isolated. Record evidence rather than asserting unexecuted results.
- Run `bin/rails test`, `bundle exec steep check --jobs 1`, and both experiment scripts when Ruby/Postgres are available. See README for setup.
