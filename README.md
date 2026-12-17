# pragmatic-rails-ddd

**Rails Way と Functional DDD を、複雑さに応じて使い分ける。**

架空の社内備品貸出 API を題材に、Ruby / Rails で関数型ドメインモデリングの恩恵をどこまで現実的に得られるかを検証するサンプル。Rails、RBS、Steep、dry-monads、Wisper を使う。すべてを Result にすることや Ruby を別の言語のように書くことが目的ではない。

## 起動

Ruby 3.4.13、Bundler、PostgreSQL 16 (Docker Compose でも可) を用意する。

~~~sh
docker compose up -d --wait db
bin/setup
bin/rails server -b 127.0.0.1
~~~

API 専用（認証・ブラウザ UI は意図的に対象外）。ローカル開発用であり、そのまま公開しないこと。PostgreSQL の接続設定は `PGHOST`、`PGPORT`、`PGUSER`、`PGPASSWORD` または `DATABASE_URL` で上書き可能。

~~~sh
curl http://localhost:3000/
curl http://localhost:3000/categories
curl http://localhost:3000/borrowers
curl http://localhost:3000/equipment_items
~~~

シードの ID は DB に依存するため、一覧で確認してから下記の ID を差し替える。

### Rails Way: カテゴリ CRUD

~~~sh
curl -X POST http://localhost:3000/categories \
  -H 'Content-Type: application/json' -d '{"category":{"name":"Audio"}}'
curl http://localhost:3000/categories
~~~

`categories`、`locations`、`borrowers`、`equipment_items` に index/show/create/update/destroy を実装。CRUD は ActiveRecord と strong parameters を直接利用。備品の状態・借り手・予約・期限は CRUD の許可属性から除外。貸出中や予約済みの備品の削除も禁止。

### Functional DDD: 貸出

~~~sh
curl -X POST http://localhost:3000/equipment_items/1/checkout \
  -H 'Content-Type: application/json' -d '{"borrower_id":1,"days":7}'
curl -X POST http://localhost:3000/equipment_items/1/reserve \
  -H 'Content-Type: application/json' -d '{"borrower_id":2}'
curl -X POST http://localhost:3000/equipment_items/1/extend \
  -H 'Content-Type: application/json' -d '{"borrower_id":1,"days":10}'
curl -X POST http://localhost:3000/equipment_items/1/return
curl http://localhost:3000/lending_events
~~~

貸出の成功は DB へのコミットを意味し、Wisper 通知の成功とは分離する。監査レコードと Outbox を同一 transaction で書き込む。別プロセスから次のコマンドを定期実行すると、コミット済みイベントを配信する（1 回の実行は最大100件）。

~~~sh
bin/rails outbox:dispatch
LIMIT=20 bin/rails outbox:dispatch
~~~

[配送・再試行・冪等性の設計](docs/outbox.md) を参照。

予約中の延長は 409 を返すのが正常。返却後の予約は保持され、予約者が次の貸出を行うと消費される。

| 操作 (`POST /equipment_items/:id/<action>`) | JSON の必要属性 |
|---|---|
| checkout | borrower_id, days |
| return | なし |
| extend | borrower_id, days（貸出時からの総日数） |
| reserve | borrower_id |
| cancel_reservation | borrower_id |
| start_maintenance | なし |
| finish_maintenance | なし |

予定日付は UTC epoch 秒、1 日は 86,400 秒（暦日や営業日は扱わない）。HTTP 200 は成立、404 は対象なし、409 は状態競合、422 は入力/日数不正、403 は借り手・予約者の不一致（認証を意味しない）。

## 読む順番

1. [業務ルール](docs/domain.md)
2. [簡単な CRUD の例](app/controllers/categories_controller.rb)
3. [ドメイン型](app/domain/lending/types.rb)、[純粋な状態遷移](app/domain/lending/operations.rb)
4. [Result を合成するワークフロー](app/use_cases/lending_workflow.rb)
5. [トランザクションと永続化](app/adapters/lending_gateway.rb)、[Outbox](app/adapters/outbox_dispatcher.rb)、[Wisper](app/adapters/wisper_event_publisher.rb)
6. [HTTP への変換](app/presenters/lending_http_response.rb) と [Controller](app/controllers/lending_controller.rb)
7. [型定義](sig/lending.rbs)、[限界の検証](docs/experiments.md)
8. [F# との実行可能な比較](comparison/fsharp/Lending.fsx)、[Result 破棄 Lint](script/result_discard_lint.rb)
9. [仕様変更実験: Rails Way / Ruby / F#](docs/change-experiment.md)

## 検証手順

~~~sh
RAILS_ENV=test bin/rails db:prepare
bin/rails test
bundle exec ruby test/domain_test.rb         # Rails/DB 不使用
bundle exec steep check --jobs 1
bundle exec ruby experiments/runtime.rb
bundle exec ruby experiments/typecheck.rb    # JSON で検出・受理・不明を報告
bundle exec ruby script/result_discard_lint.rb app
RAILS_ENV=test python3 comparison/change/verify.py ruby
bundle exec ruby comparison/shared/check_ruby.rb
bundle exec ruby test/lending_http_response_test.rb
# .NET 10 SDK がある場合（Rails や DB は不要）
bash comparison/fsharp/verify.sh
python3 comparison/change/verify.py fsharp
dotnet fsi --nologo --warnaserror+ --exec comparison/shared/CheckFsharp.fsx
~~~

CI では上記を実行し、失敗コードを含む型チェック実験は別ターゲットに隔離する。RBS の対象は domain の演算・検証済み command の補助関数・workflow・純粋な HTTP 変換。Data.define による動的な型生成部、Rails アダプター、gem の全 API は静的チェックの対象外。dry-monads の RBS は必要な API に限定した手書きのもの（公式型定義ではない）。

**検証状態:** CI は Rails/PostgreSQL と F# の独立した2ジョブで検証する。実行結果は [GitHub Actions](https://github.com/seita1996/pragmatic-rails-ddd/actions) と [実験結果](docs/experiments.md) を参照。

関連: [設計](docs/architecture.md) / [保証と制約](docs/guarantees.md) / [ADR](docs/adr/0001-where-to-use-functional-ddd.md)
