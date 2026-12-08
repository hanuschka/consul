class CreateProjektImportPrompts < ActiveRecord::Migration[7.2]
  def change
    create_table :projekt_import_prompts do |t|
      t.string :name, null: false
      t.text :body, null: false
      t.bigint :user_id

      t.timestamps
    end

    add_index(
      :projekt_import_prompts,
      "lower(name)",
      unique: true,
      name: "index_projekt_import_prompts_on_lower_name"
    )
    add_index :projekt_import_prompts, :user_id
  end
end
