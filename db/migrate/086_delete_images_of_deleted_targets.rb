class DeleteImagesOfDeletedTargets < ActiveRecord::Migration[7.2]
  TABLES = %w[models options model_groups]

  def up
    add_index :images, :parent_id

    execute <<~SQL
      CREATE FUNCTION delete_images_of_target_f()
      RETURNS TRIGGER AS $$
      BEGIN
        DELETE FROM images WHERE target_id = OLD.id;
        RETURN OLD;
      END;
      $$ LANGUAGE plpgsql;
    SQL

    TABLES.each do |table|
      execute <<~SQL
        CREATE TRIGGER delete_images_of_#{table}_t
        AFTER DELETE ON #{table}
        FOR EACH ROW
        EXECUTE FUNCTION delete_images_of_target_f();
      SQL
    end
  end

  def down
    TABLES.each do |table|
      execute "DROP TRIGGER delete_images_of_#{table}_t ON #{table}"
    end
    execute "DROP FUNCTION delete_images_of_target_f()"

    remove_index :images, :parent_id
  end
end
