class UnprotectPoollessDelegations < ActiveRecord::Migration[7.2]
  def up
    # a delegation without any pool can't be protected by a pool
    execute <<~SQL
      CREATE OR REPLACE FUNCTION unprotect_poolless_delegation_f()
      RETURNS TRIGGER AS $$
      BEGIN
        UPDATE users SET pool_protected = false
        WHERE id = OLD.user_id
          AND delegator_user_id IS NOT NULL
          AND pool_protected
          AND NOT EXISTS (
            SELECT 1 FROM access_rights WHERE user_id = OLD.user_id
          );
        RETURN OLD;
      END;
      $$ LANGUAGE plpgsql;
    SQL

    execute <<~SQL
      CREATE OR REPLACE TRIGGER unprotect_poolless_delegation_t
      AFTER DELETE ON direct_access_rights
      FOR EACH ROW
      EXECUTE FUNCTION unprotect_poolless_delegation_f();
    SQL

    execute <<~SQL
      UPDATE users SET pool_protected = false
      WHERE delegator_user_id IS NOT NULL
        AND pool_protected
        AND NOT EXISTS (
          SELECT 1 FROM access_rights WHERE user_id = users.id
        );
    SQL
  end

  def down
    execute <<~SQL
      DROP TRIGGER IF EXISTS unprotect_poolless_delegation_t ON direct_access_rights;
      DROP FUNCTION IF EXISTS unprotect_poolless_delegation_f();
    SQL
  end
end
