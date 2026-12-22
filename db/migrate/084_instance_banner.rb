class InstanceBanner < ActiveRecord::Migration[7.2]
  def up
    execute <<~SQL
      ALTER TABLE system_and_security_settings
        DROP COLUMN instance_element,
        ADD COLUMN instance_banner_text text,
        ADD COLUMN instance_banner_color text DEFAULT 'red' NOT NULL,
        ADD CONSTRAINT instance_banner_color_valid
          CHECK (instance_banner_color IN
                   ('red', 'orange', 'green', 'blue', 'purple', 'gray')
                 OR instance_banner_color ~* '^#[0-9a-f]{6}$');
    SQL
  end

  def down
    execute <<~SQL
      ALTER TABLE system_and_security_settings
        DROP CONSTRAINT instance_banner_color_valid,
        DROP COLUMN instance_banner_color,
        DROP COLUMN instance_banner_text,
        ADD COLUMN instance_element text;
    SQL
  end
end
