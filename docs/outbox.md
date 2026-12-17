# Transactional Outbox

Wisper は同期的なイベント通知の仕組みであり、プロセス停止後の再試行や durable なキューを提供するものとしては扱わない。初回実装の after_commit に依存する best-effort 配信を、次の構成に変更する。

```mermaid
sequenceDiagram
    participant C as Controller
    participant G as LendingGateway
    participant DB as PostgreSQL
    participant D as OutboxDispatcher
    participant W as Wisper
    C->>G: command
    G->>DB: BEGIN / lock
    G->>G: pure domain decision
    alt Success
        G->>DB: update state + insert audit + insert outbox
        G->>DB: COMMIT
        G-->>C: Success
    else Failure
        G-->>C: Failure (no writes)
    end
    Note over D,DB: separate polling transaction
    D->>DB: lock due row (SKIP LOCKED)
    D->>W: delivery(event ID, domain event)
    alt all subscribers succeeded
        D->>DB: mark published + commit
    else subscriber exception
        D->>DB: rollback savepoint + schedule retry + commit
    end
```

## Responsibilities

- Domain: 純粋な判断の結果に Event を含める。配送 ID、retry、Wisper を知らない。
- Gateway: 貸出更新・監査イベント・Outbox 行を同じ DB transaction で永続化する。Failure はどれも書き込まない。
- Dispatcher: 別の transaction で配信対象を 1 行ずつ claim し、Wisper の同期購読者を呼び出す。既存 transaction 内からの実行を拒否する。
- Consumer: `LendingNotification` の `lending_event_id` unique index を冪等キーとして使用する。

監査イベント ID を不変の配信識別子とし、Outbox が参照する監査イベントは変更しない（このサンプルは監査イベントの編集・削除 API を提供しない）。監査と配送状態を分離する。旧実装で作成された監査イベントは配信済みか不明なため、migration で再送しない。新規のイベントから Outbox 化する。

## Failure semantics

| タイミング | 挙動 |
|---|---|
| command の rollback | 状態・監査・Outbox すべて rollback |
| commit の後、poller が停止 | 未配信行が残り、次の poll で再開 |
| subscriber が失敗 | savepoint を rollback し attempt とエラークラスを保存、2 秒から最大5分の exponential backoff |
| subscriber 成功後、記録前にクラッシュ | 同じ ID が再配送され得る |
| 別 poller が処理中 | SKIP LOCKED で別の対象に進む |

失敗をドメイン Result に逆流させない。claim から mark までは同じ transaction / row lock を保持する。PostgreSQL 上の例示購読者の記録は Outbox と同じ DB transaction に参加し、重複は unique index で抑止する。ログ、メール、外部 API 等は rollback できない。外部 consumer にも永続的な冪等キーが必要であり、一般的な exactly-once delivery を保証しない。先行イベントが失敗中でも後続が配送されるため、厳密な順序保証もない。

## Operations

```sh
bin/rails outbox:dispatch
LIMIT=20 bin/rails outbox:dispatch
```

定期実行するプロセスは運用側で用意する。サンプルは bounded batch の rake task まで。常駐 worker、監視、最大試行回数/dead-letter、未配信の滞留検知、再処理ツール、データ保持期間、外部 consumer は未実装。失敗行は上限付きバックオフで再試行対象に残る。短い DB 内同期処理のデモなので row lock を保持したまま publish するが、遅い外部 I/O がある場合は lease / broker 等の別設計を検討する。
