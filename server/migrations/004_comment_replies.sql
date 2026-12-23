-- Add threaded reply support to task comments
ALTER TABLE wms.task_comments
    ADD COLUMN IF NOT EXISTS parent_comment_id uuid REFERENCES wms.task_comments(comment_id) ON DELETE CASCADE;

CREATE INDEX IF NOT EXISTS idx_task_comments_parent_id
    ON wms.task_comments(parent_comment_id)
    WHERE parent_comment_id IS NOT NULL;
