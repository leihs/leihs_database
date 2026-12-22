class DropSettingsUserImageUrl < ActiveRecord::Migration[7.2]
  def up
    execute "ALTER TABLE settings DROP COLUMN user_image_url"
  end

  def down
    execute "ALTER TABLE settings ADD COLUMN user_image_url character varying"
  end
end
