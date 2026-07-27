-- ============================================================
-- 脚本名称：MEM_ACCT_CODE 函数索引回滚脚本
-- 功能说明：回滚（删除）已创建的函数索引
-- 创建日期：2026-07-27
--
-- 使用说明：
--   1. 以表所属用户执行本脚本。
--   2. 确认索引名称与创建脚本一致。
--   3. 执行前建议先备份或确认回滚必要性。
-- ============================================================

DEFINE TABLE_NAME = 'YOUR_TABLE'
DEFINE INDEX_NAME = 'IDX_MEM_ACCT_CODE_CHAR'

SET ECHO ON
SET SERVEROUTPUT ON

PROMPT ======================================================
PROMPT 回滚操作：删除索引 &INDEX_NAME
PROMPT ======================================================

-- 先确认索引存在
SELECT INDEX_NAME, STATUS
FROM USER_INDEXES
WHERE TABLE_NAME = UPPER('&TABLE_NAME')
  AND INDEX_NAME = UPPER('&INDEX_NAME');

-- 执行删除
DROP INDEX &INDEX_NAME;

PROMPT 索引 &INDEX_NAME 已删除。

-- 验证删除结果
SELECT COUNT(*) AS remaining_index_count
FROM USER_INDEXES
WHERE TABLE_NAME = UPPER('&TABLE_NAME')
  AND INDEX_NAME = UPPER('&INDEX_NAME');

PROMPT 回滚完成。
SET ECHO OFF
