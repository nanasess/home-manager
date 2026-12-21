---
name: eccube-perspective
description: EC-CUBE (2 系 / 4 系、Enterprise 版) の作業で踏まえる長期的な方向性と判断基準 (CMS ではなく EC 開発のフレームワークへ、PurchaseFlow 的な機構の拡充、app/Customize/ の限界) と、ローカルでのブラウザ検証の起動方法。Use when working in ~/git-repos/ec-cube or ~/git-repos/enterprise, discussing EC-CUBE architecture / refactoring / customization, or starting EC-CUBE locally for browser or Playwright checks.
---

# EC-CUBE への目線

EC-CUBE 関連の作業では以下の長期的な方向性を踏まえる。直近のタスクが Symfony マイグレーションであっても、その背後にある本来の目標を見失わない。本家リポジトリは `~/git-repos/ec-cube`、Enterprise 版は `~/git-repos/enterprise`。

- **現状の主戦場**: 4系の Symfony マイグレーション (時間的に忙殺されている領域)。
- **本来の目標**: EC-CUBE を **CMS ではなく「EC 開発の土台となるフレームワーク」** に昇華させること。Enterprise 版がそうであるように、EC-CUBE はカスタマイズの基盤として使われるのが大半。しかし現在のコードベースは CMS として成立するように構成されており、フレームワークとしての成熟度が課題。
- **`app/Customize/` の現実**: アップグレード安全な拡張ポイントとして設計されたが、**実運用ではカスタマイズが `app/Customize/` だけで完結しないケースが多く、結局コア改変との併用になる**。さらにカスタマイズ部分の差分が見えづらくなるため、`app/Customize/` の利用は無条件に推奨される選択肢ではない。
- **既存の成果**: 4系で `PurchaseFlow` をはじめとするフレームワーク機構が導入された (`src/Eccube/Service/PurchaseFlow/` の PurchaseProcessor / ItemPreprocessor / Validator 群)。
- **今後の課題**: **Claude を含む開発者が EC 開発を徹底的に効率化できるフレームワーク** に進化させること。拡張ポイント、ドメインモデル、DX の整理を進める。
- **判断基準**: アーキテクチャ議論やリファクタ提案では、「CMS 機能の追加・改良」よりも「フレームワークとしての DX 向上」「`PurchaseFlow` 的な機構の拡充」「`app/Customize/` で本当に完結できる設計か (できない場合、コア改変が併発する前提でレビュー容易性をどう担保するか)」を優先的に評価する。

# ローカルでのブラウザ検証

**ローカルの Web サーバは symfony-cli (`symfony serve -d --port=<port>`、HTTPS) で起動する。`php -S` は使わない。** EC-CUBE のセッション cookie は SameSite / Secure 属性の制約で http:// ではブラウザに保存されず、管理画面ログインが `POST /admin/login` → 302 → `/admin/login` に戻るループになる。Playwright には `BASE_URL=https://127.0.0.1:<port>` を渡す。CI の `e2e-test.yml` が `php -S` で動くのは CI 専用の `e2e` 環境設定があるためで、ローカルの根拠にしない。

PHP が見つからない・起動しないときは `mise-tools` Skill に従う。
