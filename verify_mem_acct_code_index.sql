-- ============================================================
-- 脚本名称：MEM_ACCT_CODE 函数索引验证脚本
-- 功能说明：验证函数索引是否生效、执行计划是否走索引
-- 创建日期：2026-07-27
-- ============================================================

DEFINE TABLE_NAME  = 'YOUR_TABLE'
DEFINE INDEX_NAME  = 'IDX_MEM_ACCT_CODE_CHAR'
DEFINE TEST_PREFIX = '123'      -- 测试用前缀，替换为实际业务前缀

SET ECHO ON
SET SERVEROUTPUT ON

PROMPT ======================================================
PROMPT 验证项 1：索引元数据检查
PROMPT ======================================================

SELECT
    INDEX_NAME,
    INDEX_TYPE,
    TABLESPACE_NAME,
    STATUS,
    UNIQUENESS,
    NUM_ROWS,
    LEAF_BLOCKS,
    DISTINCT_KEYS
FROM USER_INDEXES
WHERE TABLE_NAME = UPPER('&TABLE_NAME')
  AND INDEX_NAME = UPPER('&INDEX_NAME');

PROMPT ======================================================
PROMPT 验证项 2：索引表达式检查
PROMPT ======================================================

SELECT
    INDEX_NAME,
    COLUMN_POSITION,
    COLUMN_EXPRESSION
FROM USER_IND_EXPRESSIONS
WHERE TABLE_NAME = UPPER('&TABLE_NAME')
  AND INDEX_NAME = UPPER('&INDEX_NAME');

PROMPT ======================================================
PROMPT 验证项 3：执行计划验证（LIKE 前缀匹配）
PROMPT ======================================================

EXPLAIN PLAN FOR
SELECT *
FROM &TABLE_NAME
WHERE TO_CHAR(MEM_ACCT_CODE) LIKE '&TEST_PREFIX%';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY());

PROMPT
PROMPT 预期：Operation 列出现 "INDEX RANGE SCAN"，
PROMPT       Object Name 为 "&INDEX_NAME"
PROMPT

PROMPT ======================================================
PROMPT 验证项 4：结果正确性验证（与全表扫描对比行数）
PROMPT ======================================================

-- 使用 HINT 强制走索引的行数
SELECT /*+ INDEX(&TABLE_NAME &INDEX_NAME) */
       COUNT(*) AS index_match_count
FROM &TABLE_NAME
WHERE TO_CHAR(MEM_ACCT_CODE) LIKE '&TEST_PREFIX%';

-- 全表扫描的行数（对比用，数据量小时可用）
-- SELECT /*+ FULL(&TABLE_NAME) */
--        COUNT(*) AS full_match_count
-- FROM &TABLE_NAME
-- WHERE TO_CHAR(MEM_ACCT_CODE) LIKE '&TEST_PREFIX%';

PROMPT 验证脚本执行完毕。
SET ECHO OFF
