class DropMs365AliasesAndLdapConfig < ActiveRecord::Migration[7.2]
  include Leihs::MigrationHelper

  EMAIL_REGEX = '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'

  def up
    drop_table :ms365_mailboxes_aliases
    remove_column :settings, :ldap_config
  end

  def down
    add_column :settings, :ldap_config, :string

    create_table :ms365_mailboxes_aliases, id: :uuid do |t|
      t.text :ms365_mailbox_id, null: false
      t.text :email, null: false
    end

    add_auto_timestamps(:ms365_mailboxes_aliases,
      created_at_null: false,
      updated_at_null: false)
    audit_table(:ms365_mailboxes_aliases)

    add_foreign_key :ms365_mailboxes_aliases, :ms365_mailboxes,
      column: :ms365_mailbox_id,
      primary_key: :id,
      on_delete: :cascade

    add_check_constraint :ms365_mailboxes_aliases,
      "email ~* '#{EMAIL_REGEX}'",
      name: "ms365_mailboxes_aliases_email_is_valid"

    add_index :ms365_mailboxes_aliases, :email, unique: true
    add_index :ms365_mailboxes_aliases, :ms365_mailbox_id
  end
end
