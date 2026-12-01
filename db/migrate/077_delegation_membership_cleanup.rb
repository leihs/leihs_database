class DelegationMembershipCleanup < ActiveRecord::Migration[7.2]
  TRIGGERS = {
    delegations_direct_users: "delegations_direct_users_cleanup",
    delegations_groups: "delegations_groups_cleanup",
    groups_users: "groups_users_delegations_cleanup"
  }

  def up
    # deletes sessions and unsubmitted reservations of a user who is
    # no longer a (direct or group) member of the delegation
    execute <<~SQL
      CREATE OR REPLACE FUNCTION delegation_membership_cleanup(
        p_delegation_id uuid, p_user_id uuid
      ) RETURNS void AS $$
      BEGIN
        IF NOT EXISTS (
          SELECT 1 FROM delegations_users
          WHERE delegation_id = p_delegation_id AND user_id = p_user_id
        ) THEN
          DELETE FROM user_sessions
          WHERE delegation_id = p_delegation_id AND user_id = p_user_id;

          DELETE FROM reservations
          WHERE user_id = p_delegation_id
            AND delegated_user_id = p_user_id
            AND status = 'unsubmitted';
        END IF;
      END;
      $$ LANGUAGE plpgsql;
    SQL

    execute <<~SQL
      CREATE OR REPLACE FUNCTION delegations_direct_users_cleanup_f()
      RETURNS TRIGGER AS $$
      BEGIN
        PERFORM delegation_membership_cleanup(OLD.delegation_id, OLD.user_id);
        RETURN OLD;
      END;
      $$ LANGUAGE plpgsql;
    SQL

    execute <<~SQL
      CREATE OR REPLACE FUNCTION delegations_groups_cleanup_f()
      RETURNS TRIGGER AS $$
      BEGIN
        PERFORM delegation_membership_cleanup(OLD.delegation_id, gu.user_id)
        FROM groups_users gu
        WHERE gu.group_id = OLD.group_id;
        RETURN OLD;
      END;
      $$ LANGUAGE plpgsql;
    SQL

    execute <<~SQL
      CREATE OR REPLACE FUNCTION groups_users_delegations_cleanup_f()
      RETURNS TRIGGER AS $$
      BEGIN
        PERFORM delegation_membership_cleanup(dg.delegation_id, OLD.user_id)
        FROM delegations_groups dg
        WHERE dg.group_id = OLD.group_id;
        RETURN OLD;
      END;
      $$ LANGUAGE plpgsql;
    SQL

    TRIGGERS.each do |table, name|
      execute <<~SQL
        CREATE TRIGGER #{name}_t
        AFTER DELETE ON #{table}
        FOR EACH ROW
        EXECUTE FUNCTION #{name}_f();
      SQL
    end
  end

  def down
    TRIGGERS.each do |table, name|
      execute <<~SQL
        DROP TRIGGER IF EXISTS #{name}_t ON #{table};
        DROP FUNCTION IF EXISTS #{name}_f();
      SQL
    end

    execute <<~SQL
      DROP FUNCTION IF EXISTS delegation_membership_cleanup(uuid, uuid);
    SQL
  end
end
