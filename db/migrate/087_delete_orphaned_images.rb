class DeleteOrphanedImages < ActiveRecord::Migration[7.2]
  def up
    # images without an existing target, thumbnails are deleted by cascade
    execute <<~SQL
      DELETE FROM images
      WHERE parent_id IS NULL
        AND NOT EXISTS (SELECT 1 FROM models WHERE id = images.target_id)
        AND NOT EXISTS (SELECT 1 FROM options WHERE id = images.target_id)
        AND NOT EXISTS (SELECT 1 FROM model_groups WHERE id = images.target_id);
    SQL

    # thumbnails with a wrong target which duplicate a correct one
    execute <<~SQL
      DELETE FROM images bad
      USING images parent, images good
      WHERE bad.parent_id = parent.id
        AND bad.target_id IS DISTINCT FROM parent.target_id
        AND good.parent_id = parent.id
        AND good.target_id = parent.target_id
        AND good.content = bad.content
        AND NOT EXISTS (SELECT 1 FROM models WHERE cover_image_id = bad.id)
        AND NOT EXISTS (SELECT 1 FROM options WHERE cover_image_id = bad.id);
    SQL

    # remaining thumbnails with a wrong target
    execute <<~SQL
      UPDATE images
      SET target_id = parent.target_id, target_type = parent.target_type
      FROM images parent
      WHERE images.parent_id = parent.id
        AND images.target_id IS DISTINCT FROM parent.target_id;
    SQL
  end

  def down
  end
end
