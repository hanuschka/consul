class CreateProjektPressSettings < ActiveRecord::Migration[7.2]
  def change
    create_table :projekt_press_settings do |t|
      t.references :projekt, null: false, foreign_key: true, index: { unique: true }
      t.integer :phase_ids, array: true
      t.jsonb :content, null: false, default: {}
      t.jsonb :texts, null: false, default: {}

      t.timestamps
    end
  end
end
