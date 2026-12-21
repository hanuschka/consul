class AddAdmEmailOnNewFormularAnswerToUsers < ActiveRecord::Migration[7.2]
  def change
    add_column :users, :adm_email_on_new_formular_answer, :boolean, default: false
  end
end
