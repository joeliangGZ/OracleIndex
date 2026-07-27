-- ============================================================
-- 脚本名称：MEM_ACCT_CODE 函数索引创建脚本
-- 功能说明：为 NUMBER 类型的 MEM_ACCT_CODE 字段创建 TO_CHAR 函数索引，
--           以支持前缀匹配查询走索引范围扫描
-- 创建日期：2026-07-27
--
-- 使用说明：
--   1. 将下方 &TABLE_NAME 等替换变量替换为实际值，
--      或在 SQL*Plus 中执行时自动提示输入。
--   2. 以表所属用户（schema owner）执行本脚本。
--   3. 执行前确保用户拥有 CREATE INDEX 和 QUERY REWRITE 权限。
-- ============================================================

-- ============================================================
-- 【变量定义区】——按实际情况修改
-- ============================================================
DEFINE TABLE_NAME   = 'YOUR_TABLE'        -- 业务表名
DEFINE INDEX_NAME   = 'IDX_MEM_ACCT_CODE_CHAR'  -- 索引名
DEFINE INDEX_TS     = 'YOUR_INDEX_TS'     -- 索引表空间名
DEFINE SCHEMA_NAME  = 'YOUR_SCHEMA'       -- schema 名
DEFINE TEST_PREFIX  = '123'               -- 验证用前缀（示例）

SET ECHO ON
SET TIMING ON
SET SERVEROUTPUT ON

-- ============================================================
-- 第一部分：环境检查
-- ============================================================
PROMPT ======================================================
PROMPT 【1/5】环境检查
PROMPT ======================================================

-- 1.1 检查表是否存在
SELECT '表存在' AS check_result
FROM USER_TABLES
WHERE TABLE_NAME = UPPER('&TABLE_NAME');

-- 1.2 检查 MEM_ACCT_CODE 字段类型
SELECT COLUMN_NAME, DATA_TYPE, DATA_LENGTH, NULLABLE
FROM USER_TAB_COLUMNS
WHERE TABLE_NAME = UPPER('&TABLE_NAME')
  AND COLUMN_NAME = 'MEM_ACCT_CODE';

-- 1.3 检查 QUERY REWRITE 权限
SELECT PRIVILEGE
FROM USER_SYS_PRIVS
WHERE PRIVILEGE = 'QUERY REWRITE';

-- 1.4 查看数据量和分布
SELECT
    COUNT(*)                          AS total_rows,
    COUNT(DISTINCT MEM_ACCT_CODE)     AS distinct_codes,
    MIN(MEM_ACCT_CODE)                AS min_code,
    MAX(MEM_ACCT_CODE)                AS max_code,
    COUNT(CASE WHEN MEM_ACCT_CODE IS NULL THEN 1 END) AS null_count
FROM &TABLE_NAME;

-- 1.5 估算索引空间（粗略）
SELECT ROUND(COUNT(*) * 20 / 1024 / 1024, 2) AS estimated_index_size_mb
FROM &TABLE_NAME;

-- ============================================================
-- 第二部分：创建函数索引
-- ============================================================
PROMPT ======================================================
PROMPT 【2/5】创建函数索引 &INDEX_NAME
PROMPT ======================================================

-- 说明：
--   - NOLOGGING：加快创建速度，减少日志量；创建后建议做一次全量备份
--   - COMPUTE STATISTICS：创建索引时同时收集统计信息，省去后续单独收集
--   - 若表数据量极大（千万级以上），可在 ON 前增加 ONLINE 关键字避免锁表
--   - 若需要定长格式（如左补零），可将 TO_CHAR(MEM_ACCT_CODE)
--     改为 TO_CHAR(MEM_ACCT_CODE, 'FM0000000000')，位数按实际调整
CREATE INDEX &INDEX_NAME
ON &TABLE_NAME (TO_CHAR(MEM_ACCT_CODE))
TABLESPACE &INDEX_TS
PCTFREE 10
INITRANS 2
MAXTRANS 255
STORAGE (
    INITIAL 64K
    NEXT 64K
    MINEXTENTS 1
    MAXEXTENTS UNLIMITED
    PCTINCREASE 0
)
NOLOGGING
COMPUTE STATISTICS;

PROMPT 索引 &INDEX_NAME 创建完成。

-- ============================================================
-- 第三部分：验证索引
-- ============================================================
PROMPT ======================================================
PROMPT 【3/5】验证索引元数据
PROMPT ======================================================

-- 3.1 确认索引已创建且状态有效
SELECT INDEX_NAME, INDEX_TYPE, TABLESPACE_NAME, STATUS, UNIQUENESS
FROM USER_INDEXES
WHERE TABLE_NAME = UPPER('&TABLE_NAME')
  AND INDEX_NAME = UPPER('&INDEX_NAME');

-- 3.2 查看索引列表达式（确保为 TO_CHAR(MEM_ACCT_CODE)）
SELECT INDEX_NAME, COLUMN_POSITION, COLUMN_EXPRESSION
FROM USER_IND_EXPRESSIONS
WHERE TABLE_NAME = UPPER('&TABLE_NAME')
  AND INDEX_NAME = UPPER('&INDEX_NAME');

-- ============================================================
-- 第四部分：执行计划验证
-- ============================================================
PROMPT ======================================================
PROMPT 【4/5】执行计划验证
PROMPT ======================================================

-- 清空 plan_table（可选）
-- DELETE FROM PLAN_TABLE;
-- COMMIT;

-- 4.1 生成执行计划
EXPLAIN PLAN FOR
SELECT *
FROM &TABLE_NAME
WHERE TO_CHAR(MEM_ACCT_CODE) LIKE '&TEST_PREFIX%';

-- 4.2 查看执行计划
-- 预期结果：Operation 列应包含 "INDEX RANGE SCAN"，
--           Object Name 列应为 "&INDEX_NAME"
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY());

-- ============================================================
-- 第五部分：收集统计信息（兜底，若 COMPUTE STATISTICS 不满足时使用）
-- ============================================================
PROMPT ======================================================
PROMPT 【5/5】补充收集统计信息
PROMPT ======================================================

BEGIN
    DBMS_STATS.GATHER_INDEX_STATS(
        OWNNAME          => UPPER('&SCHEMA_NAME'),
        INDNAME          => UPPER('&INDEX_NAME'),
        ESTIMATE_PERCENT => 100,
        NO_INVALIDATE    => FALSE
    );
    DBMS_OUTPUT.PUT_LINE('索引统计信息收集完成。');
END;
/

PROMPT ======================================================
PROMPT 脚本执行完毕。
PROMPT 请检查上方输出：
PROMPT   1. 索引 STATUS 为 VALID
PROMPT   2. COLUMN_EXPRESSION 为 TO_CHAR(MEM_ACCT_CODE)
PROMPT   3. 执行计划走 INDEX RANGE SCAN
PROMPT ======================================================

SET ECHO OFF
SET TIMING OFF
