# The start view of plans and offers chooses one of three views (tiles, rows, table) since
# 06.12.2026. What was saved as "list" was the table, and stays the table.
class TurnListStartViewsIntoTables < ActiveRecord::Migration[7.2]
  KEYS = %w[municipal_plans.default_view offers.default_view].freeze

  def up
    Setting.where(key: KEYS, value: "list").update_all(value: "table")
  end

  def down
    Setting.where(key: KEYS, value: "table").update_all(value: "list")
    Setting.where(key: KEYS, value: "rows").update_all(value: "list")
  end
end
