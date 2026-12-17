class AddOwnGoalsToSDGGoals < ActiveRecord::Migration[7.2]
  def change
    change_table :sdg_goals, bulk: true do |t|
      t.boolean :own, null: false, default: false
      t.string :short_code
      t.integer :position, null: false, default: 0
    end
    add_index :sdg_goals, "LOWER(short_code)", unique: true, name: "index_sdg_goals_on_lower_short_code"

    create_table :sdg_goal_translations do |t|
      t.bigint :sdg_goal_id, null: false
      t.string :locale, null: false
      t.string :own_title
      t.timestamps
    end
    add_index :sdg_goal_translations, :sdg_goal_id
    add_index :sdg_goal_translations, :locale
  end
end
