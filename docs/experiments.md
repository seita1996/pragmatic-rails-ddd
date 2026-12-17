# Experiments: Ruby の強みと限界を観測する

Ruby を関数型言語ではないと単純化しない。Ruby + gradual typing と静的型付き言語の設計・保証の違いを測る。

## Runtime

`bundle exec ruby experiments/runtime.rb`

- Data の浅い不変性。動的値に対して不変条件が保証されるわけではない。
- 生の Data には不正な state を作れるが、OnLoan / LoanPeriod は constructor で拒否する。with 経路も検証する。
- Failure は truthy。アンラップで例外が起き得る。bind は Failure なら後続 block を呼ばない。
- 部分適用の構築時は関数本体が動かず、実行ごとに副作用が起きる（memoization ではない）。
- 戻り値の型が変わらなくても副作用は起き得る。

## Static analysis

`bundle exec ruby experiments/typecheck.rb`

1 fixture = 1 Steep 実行。不正 fixture が通常 CI の型チェックを汚染しない。正の対照（valid_transition）、既知の型不一致（invalid_transition, explicit_factory）が正常に区別できなければ実験結果は無効とする。syntax/RBS/設定エラーで終了した場合は検出成功として数えない。

| fixture | 検証したい問い |
|---|---|
| valid_transition | 正常な返却が受理されるか |
| invalid_transition | Available の return が拒否されるか |
| unchecked_transition | untyped の境界で同じ誤用が受理されるか |
| missing_state | Disposed を加えた後に label の修正漏れを検出するか（戻り値 String） |
| curry | curry による部分適用後の引数型を追跡するか |
| explicit_factory | 明示的な Proc 型を使えば不正引数を検出するか |
| ignored_result | Failure を無視して正常値を返しても受理されるか |
| valid_command | 検証済み Checkout を domain に渡せるか |
| invalid_command | LoanPeriod を欠く Checkout を拒否するか |
| raw_command | 未検証の Input を domain に直接渡す誤用を拒否するか |

JSON の分類は accepted / rejected / inconclusive。accepted は意味的に安全という意味ではない。rejected も、どの診断が出たかをログで読む必要がある。CI は JSON を artifact に保存する。実測していない分類を README に書かない。

## Database

`bin/rails test test/api_test.rb test/transaction_limit_test.rb`

同時貸出の直列化、失敗時に監査ログを増やさないこと、外側 transaction の rollback と Outbox 作成抑止を検証する。負の対照として「Failure を返しただけの transaction はコミットされる」例も含む。

## Property

`bundle exec ruby test/domain_test.rb`

固定 seed で貸出日数と利用者区分を生成し、成功/失敗と期限の整合を検査する。さらに到達可能な状態の操作履歴を生成し、入力の不変性、イベント ID と時刻、期限、予約の整合を検証する。有限のサンプルであり、数学的証明ではない。

## F# comparison

`bash comparison/fsharp/verify.sh` (.NET 10 SDK)

貸出と返却のルールの一部を F# の discriminated union・private constructor・標準 Result で実装。Rails の永続化、Wisper、HTTP、全ての業務操作は再実装しない。比較対象を小さくし、同じ問いに対するコンパイラ診断を観測する。

| 比較対象 | Ruby / Steep (初回観測) | F# の観測（CI） |
|---|---|---|
| Available の return | rejected | FS0001 |
| 部分適用後の引数型 | accepted | FS0001 |
| 状態追加後の match 漏れ | rejected (戻り値型) | FS0025（警告をエラー化） |
| Result を文として捨てる | accepted | FS0020（警告をエラー化） |
| 明示的な ignore | Ruby では可能 | F# でも accepted |

[初回 F# 実行ログ](https://github.com/seita1996/pragmatic-rails-ddd/actions/runs/50042675972) で正の対照（12 assertions）と負の対照4件、明示的な ignore の受理すべてを確認した。Ruby と F# ではコンパイラ・設定・表現方法が異なるため、言語全体の絶対的な優劣を主張しない。

F# の正の対照は、貸出日数・予約・延滞・返却・部分適用時の副作用回数を検証する。負の対照は失敗させるだけでなく、fixture 自身に期待した診断番号が出ることを確認する。警告は `--warnaserror+` を使って失敗にする。Result を必ず検査する言語という主張はしない。F# は正格評価で、部分適用は遅延評価一般ではなく、実行時例外や副作用も許される。LoanPeriod の範囲は F# の型だけでなく smart constructor により保証している。

## Result discard lint

`bundle exec ruby script/result_discard_lint.rb app` は Ripper の AST から、既知 Result producer の呼び出しが非末尾の文として捨てられるケースを検出する。Steep が受理した `experiments/typecheck/ignored_result.rb` が Lint によって検出されることを実ファイルでテストする。意図的な負の fixture は app の検査対象外。

これは型による must-use ではない。未使用変数への代入、名前を付け替えた producer、任意の Proc#call、文末の戻り値を無視する呼び出し元（each 等）、反射的メソッド呼び出しは網羅しない。正規表現ではなく AST を使用するが、型・データフロー解析までは行わない。lint の対象メソッド一覧は RBS とは独立で、API の変更時に同期が必要。

## Outbox

`bin/rails test test/outbox_test.rb` では、遅延配送、同一 ID の再配信、失敗直後の再配信抑止とバックオフ、再試行、同時 poller の skip-lock、未コミット transaction 内の配送拒否を検証する。[詳細](outbox.md)。


## 初回観測 (GitHub Actions #2)

[実行ログ](https://github.com/seita1996/pragmatic-rails-ddd/actions/runs/50039031705) — Ruby 3.4.13 / Rails 8.1.4.1 / dry-monads 1.11.1 / Steep 2.1.0 / RBS 4.3.0。

| fixture | 観測 |
|---|---|
| valid_transition | accepted |
| invalid_transition | rejected — ArgumentTypeMismatch |
| unchecked_transition | accepted |
| missing_state | rejected — 戻り値型が String \| nil になるため（網羅性専用の診断ではない） |
| curry | accepted — 間違った引数を渡しても検出されなかった |
| explicit_factory | rejected — ArgumentTypeMismatch |
| ignored_result | accepted |

Rails / domain tests は 14 tests, 444 assertions、単独 domain は 6 tests, 401 assertions で失敗なし。runtime 実験も成功した。一方で通常コードの typecheck では generic な failure factory にシンボルリテラルを渡すと Failure[Symbol] に広がり、閉じた error union と不整合となった。アプリ側はエラー型を明示した Lending::Results.failure に修正。新たに generic_symbol fixture を分離し、この制約を再現する。

評価: 直接の Union 型による誤状態操作・戻り値の不整合は検出できる。動的型境界、部分適用、Result の破棄は今回の構成では検出できなかった。実装方法と Steep のバージョンに依存する観測であり、Ruby に可能なあらゆる型安全性への一般化はしない。

## 修正後の確認 (GitHub Actions #3)

[実行ログ](https://github.com/seita1996/pragmatic-rails-ddd/actions/runs/50039522271) — 同一 Ruby / Steep 環境で全ステップ成功。

- Rails 集約テスト: 16 tests / 455 assertions、失敗・エラー・スキップなし。
- Rails 非依存の domain テスト: 6 tests / 401 assertions、失敗なし。
- Steep: 型エラーなし。
- Runtime: 全11観測が true（生成経路、浅い不変性、Result、カリー化、短絡、副作用の観測）。
- typecheck: 8 fixture すべて分類可能。上表の7件は同じ分類、追加した generic_symbol は rejected (MethodBodyTypeMismatch)。

型エラーの修正にはドメインエラーに特化した RBS 定義が必要だった。汎用の関数やカリー化の自動推論に依存しない設計判断の具体的な根拠になる。

Gemfile.lock と schema.rb はこの CI で生成したもの。macOS arm64 対応 platform を lock に追加したが、実行検証環境は Linux/PostgreSQL 16 である。

## 仕様変更実験

[同じ状態追加を3方式に適用する実行可能な実験](change-experiment.md) と、実際の HTTP error union を一時的に拡張する負の対照を追加。

## 参考資料

- [Ruby Data](https://docs.ruby-lang.org/en/4.0/Data.html): 浅い不変性、constructors、with。
- [Ruby Proc#curry](https://docs.ruby-lang.org/en/4.0/Proc.html#method-i-curry): 部分適用と引数数。
- [Steep narrowing](https://github.com/soutaro/steep/blob/master/doc/narrowing.md): Union の絞り込み。
- [dry-monads Result](https://hanakai.org/learn/dry/dry-monads/v1.8/result): 失敗を値で表す。
- [Rails Transactions](https://api.rubyonrails.org/classes/ActiveRecord/Transactions/ClassMethods.html): 例外と rollback。
- [F# discriminated unions](https://learn.microsoft.com/en-us/dotnet/fsharp/language-reference/discriminated-unions): 直和型。
