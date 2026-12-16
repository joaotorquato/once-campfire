class AddThreadsToMessages < ActiveRecord::Migration[8.2]
  def change
    add_reference :messages, :parent, foreign_key: { to_table: :messages }, index: true
    add_column :messages, :replies_count, :integer, null: false, default: 0
  end
end
