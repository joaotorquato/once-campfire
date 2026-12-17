class AddEditedAtToMessages < ActiveRecord::Migration[8.2]
  def change
    add_column :messages, :edited_at, :datetime
  end
end
