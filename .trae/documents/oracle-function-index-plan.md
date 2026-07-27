# Oracle MEM_ACCT_CODE 字段函数索引创建计划

## 1. 需求概述

**问题**：业务表中 `MEM_ACCT_CODE` 字段为 `NUMBER` 类型，需要使用**前缀匹配**（如 `LIKE '123%'`）进行查询，但直接对 NUMBER 字段做前缀匹配无法使用普通 B-Tree 索引，导致全表扫描性能差。

**目标**：通过创建基于 `TO_CHAR(MEM_ACCT_CODE)` 的**函数索引（Function-Based Index, FBI）**，使前缀匹配查询能够走索引范围扫描，提升查询性能。

---

## 2. 当前状态分析

### 2.1 字段与数据特征

| 项 | 说明 |
|---|---|
| 字段名 | `MEM_ACCT_CODE` |
| 字段类型 | `NUMBER` |
| 业务场景 | 账号编码，需要按前缀模糊匹配 |
| 查询模式 | `WHERE TO_CHAR(MEM_ACCT_CODE) LIKE '前缀%'` |
| 当前索引 | 无函数索引（待创建） |

### 2.2 为什么需要函数索引

- 普通 B-Tree 索引只能加速 `=`、`>`、`<`、`BETWEEN` 等基于原值的比较
- 对 NUMBER 字段做前缀匹配本质上是对**字符串形式**做 `LIKE` 比较
- 如果查询中使用了 `TO_CHAR(MEM_ACCT_CODE) LIKE 'xxx%'`，Oracle 无法使用普通索引
- 函数索引将表达式 `TO_CHAR(MEM_ACCT_CODE)` 的计算结果预先存储在索引结构中，查询时可直接匹配

### 2.3 前置条件

- 执行用户需要拥有 `CREATE INDEX` 或 `CREATE ANY INDEX` 系统权限
- 执行用户需要拥有 `QUERY REWRITE` 系统权限（或表所属 schema 的 `QUERY REWRITE` 对象权限）
- 表空间有足够空间存储索引数据
- Oracle 版本需支持函数索引（Oracle 8i 及以上，当前主流版本均支持）

---

## 3. 完整操作流程

### 步骤 1：检查表结构和数据量

```sql
-- 1.1 查看表结构，确认字段类型
DESC 你的表名;

-- 1.2 查看表的数据量（用于评估索引创建时间和空间）
SELECT COUNT(*) FROM 你的表名;

-- 1.3 查看 MEM_ACCT_CODE 的分布情况
SELECT 
    COUNT(DISTINCT MEM_ACCT_CODE) AS distinct_count,
    MIN(MEM_ACCT_CODE) AS min_val,
    MAX(MEM_ACCT_CODE) AS max_val,
    COUNT(*) FILTER (WHERE MEM_ACCT_CODE IS NULL) AS null_count
FROM 你的表名;
```

### 步骤 2：确认权限

```sql
-- 检查当前用户是否有 QUERY REWRITE 权限
SELECT * FROM USER_SYS_PRIVS WHERE PRIVILEGE = 'QUERY REWRITE';

-- 如果没有，需要 DBA 授权（DBA 执行）
-- GRANT QUERY REWRITE TO 你的用户名;
```

### 步骤 3：创建函数索引

```sql
-- 方案 A：标准函数索引（推荐）
CREATE INDEX IDX_MEM_ACCT_CODE_CHAR 
ON 你的表名 (TO_CHAR(MEM_ACCT_CODE))
TABLESPACE 你的索引表空间名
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
```

> **注意**：`NOLOGGING` 可加快创建速度，但会导致无法通过归档日志恢复；如需恢复，创建后建议立即做一次全备。

### 步骤 4：验证索引是否被使用

```sql
-- 4.1 查看执行计划
EXPLAIN PLAN FOR
SELECT * FROM 你的表名
WHERE TO_CHAR(MEM_ACCT_CODE) LIKE '123%';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY());

-- 预期结果：应看到 INDEX RANGE SCAN 走 IDX_MEM_ACCT_CODE_CHAR

-- 4.2 实际执行并查看是否走索引（需要有执行权限）
SELECT /*+ INDEX(你的表名 IDX_MEM_ACCT_CODE_CHAR) */
       * 
FROM 你的表名
WHERE TO_CHAR(MEM_ACCT_CODE) LIKE '123%';
```

### 步骤 5：收集统计信息（可选，若创建时未指定 COMPUTE STATISTICS）

```sql
BEGIN
    DBMS_STATS.GATHER_TABLE_STATS(
        OWNNAME    => '你的用户名',
        TABNAME    => '你的表名',
        ESTIMATE_PERCENT => 100,
        CASCADE    => TRUE,
        METHOD_OPT => 'FOR ALL COLUMNS SIZE SKEWONLY'
    );
END;
/
```

---

## 4. 完整 SQL 修改脚本

> 将脚本中以下占位符替换为实际值：
> - `YOUR_TABLE` → 实际业务表名
> - `YOUR_SCHEMA` → 表所属 schema（用户名）
> - `YOUR_INDEX_TS` → 索引表空间名
> - `IDX_MEM_ACCT_CODE_CHAR` → 建议的索引名，可按命名规范调整

```sql
-- ============================================================
-- 脚本名称：MEM_ACCT_CODE 函数索引创建脚本
-- 功能说明：为 NUMBER 类型的 MEM_ACCT_CODE 字段创建 TO_CHAR 函数索引，
--           以支持前缀匹配查询走索引范围扫描
-- 创建日期：2026-07-27
-- ============================================================

-- ============================================================
-- 第一部分：环境检查
-- ============================================================

-- 1. 检查表是否存在
SELECT TABLE_NAME 
FROM USER_TABLES 
WHERE TABLE_NAME = 'YOUR_TABLE';

-- 2. 检查 MEM_ACCT_CODE 字段类型
SELECT COLUMN_NAME, DATA_TYPE, DATA_LENGTH, NULLABLE
FROM USER_TAB_COLUMNS
WHERE TABLE_NAME = 'YOUR_TABLE'
  AND COLUMN_NAME = 'MEM_ACCT_CODE';

-- 3. 检查 QUERY REWRITE 权限
SELECT PRIVILEGE 
FROM USER_SYS_PRIVS 
WHERE PRIVILEGE = 'QUERY REWRITE';

-- 4. 查看数据量和分布
SELECT 
    COUNT(*) AS total_rows,
    COUNT(DISTINCT MEM_ACCT_CODE) AS distinct_codes,
    MIN(MEM_ACCT_CODE) AS min_code,
    MAX(MEM_ACCT_CODE) AS max_code
FROM YOUR_TABLE;

-- ============================================================
-- 第二部分：创建函数索引
-- ============================================================

-- 创建基于 TO_CHAR(MEM_ACCT_CODE) 的函数索引
CREATE INDEX IDX_MEM_ACCT_CODE_CHAR 
ON YOUR_TABLE (TO_CHAR(MEM_ACCT_CODE))
TABLESPACE YOUR_INDEX_TS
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

-- ============================================================
-- 第三部分：验证索引
-- ============================================================

-- 1. 确认索引已创建
SELECT INDEX_NAME, INDEX_TYPE, TABLESPACE_NAME, STATUS, UNIQUENESS
FROM USER_INDEXES
WHERE TABLE_NAME = 'YOUR_TABLE'
  AND INDEX_NAME = 'IDX_MEM_ACCT_CODE_CHAR';

-- 2. 查看索引列表达式
SELECT INDEX_NAME, COLUMN_EXPRESSION, COLUMN_POSITION
FROM USER_IND_EXPRESSIONS
WHERE TABLE_NAME = 'YOUR_TABLE'
  AND INDEX_NAME = 'IDX_MEM_ACCT_CODE_CHAR';

-- 3. 生成执行计划验证
EXPLAIN PLAN FOR
SELECT * FROM YOUR_TABLE
WHERE TO_CHAR(MEM_ACCT_CODE) LIKE '123%';

-- 查看执行计划（预期：INDEX RANGE SCAN on IDX_MEM_ACCT_CODE_CHAR）
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY());

-- ============================================================
-- 第四部分：收集统计信息（如创建时未使用 COMPUTE STATISTICS）
-- ============================================================

BEGIN
    DBMS_STATS.GATHER_INDEX_STATS(
        OWNNAME => 'YOUR_SCHEMA',
        INDNAME => 'IDX_MEM_ACCT_CODE_CHAR',
        ESTIMATE_PERCENT => 100
    );
END;
/

-- ============================================================
-- 第五部分：回滚脚本（如需回滚）
-- ============================================================
-- DROP INDEX IDX_MEM_ACCT_CODE_CHAR;
```

---

## 5. 关键注意事项与最佳实践

### 5.1 查询写法必须与索引表达式**完全一致**

| 查询写法 | 是否走索引 | 原因 |
|---|---|---|
| `WHERE TO_CHAR(MEM_ACCT_CODE) LIKE '123%'` | ✅ 是 | 表达式与索引定义完全一致 |
| `WHERE TO_CHAR(MEM_ACCT_CODE, 'FM999999999') LIKE '123%'` | ❌ 否 | 格式参数不同，表达式不一致 |
| `WHERE MEM_ACCT_CODE LIKE '123%'` | ❌ 否 | 对 NUMBER 直接 LIKE，隐式转换不匹配 |
| `WHERE TO_CHAR(NVL(MEM_ACCT_CODE, 0)) LIKE '123%'` | ❌ 否 | 多了 NVL 函数，表达式不一致 |

> **重要**：函数索引的匹配基于**完全一致的文本表达式**，包括大小写、空格、参数格式等都必须完全相同。

### 5.2 NULL 值处理

- 函数索引中，`TO_CHAR(NULL)` 的结果为 `NULL`
- B-Tree 索引**不存储全 NULL 的条目**
- 如果 `MEM_ACCT_CODE` 可能为 NULL，且查询需要包含 NULL 值，建议使用：
  ```sql
  CREATE INDEX IDX_MEM_ACCT_CODE_CHAR 
  ON YOUR_TABLE (TO_CHAR(NVL(MEM_ACCT_CODE, -1)));
  ```
  对应查询也需改为：`WHERE TO_CHAR(NVL(MEM_ACCT_CODE, -1)) LIKE '123%'`

### 5.3 格式参数选择

如果业务上需要固定长度的账号（如左补零），需要在索引和查询中使用相同的格式模型：

```sql
-- 例如：10位定长，左补零
CREATE INDEX IDX_MEM_ACCT_CODE_CHAR 
ON YOUR_TABLE (TO_CHAR(MEM_ACCT_CODE, 'FM0000000000'));

-- 查询必须使用相同格式
WHERE TO_CHAR(MEM_ACCT_CODE, 'FM0000000000') LIKE '00123%'
```

> 请根据实际业务需求确认是否需要格式参数。

### 5.4 前缀匹配的限制

- `LIKE '前缀%'` → ✅ 可以走索引范围扫描
- `LIKE '%后缀'` → ❌ 无法走索引范围扫描（需要反向函数索引）
- `LIKE '%中缀%'` → ❌ 无法走 B-Tree 索引（需要 Oracle Text 全文索引）

### 5.5 索引空间估算

索引大小 ≈ 行数 × (平均字符长度 + 6字节 ROWID + 开销)
- 100 万行，平均 10 位账号 ≈ 约 15~20 MB
- 1000 万行 ≈ 约 150~200 MB

可通过以下 SQL 估算：
```sql
SELECT COUNT(*) * 20 / 1024 / 1024 AS estimated_size_mb
FROM YOUR_TABLE;
```

### 5.6 大表创建索引建议

如果表数据量很大（千万级以上），建议使用 `ONLINE` 模式避免锁表：

```sql
CREATE INDEX IDX_MEM_ACCT_CODE_CHAR 
ON YOUR_TABLE (TO_CHAR(MEM_ACCT_CODE))
TABLESPACE YOUR_INDEX_TS
ONLINE
NOLOGGING
COMPUTE STATISTICS;
```

---

## 6. 验证步骤

### 6.1 创建后验证清单

- [ ] 索引已创建，状态为 VALID（查询 `USER_INDEXES.STATUS`）
- [ ] 索引表达式正确（查询 `USER_IND_EXPRESSIONS.COLUMN_EXPRESSION`）
- [ ] 目标查询走 INDEX RANGE SCAN（`EXPLAIN PLAN` 验证）
- [ ] 查询逻辑结果正确（对比全表扫描结果）
- [ ] 性能提升符合预期（对比执行前后 COST 和耗时）

### 6.2 性能对比测试

```sql
-- 启用执行统计
SET AUTOTRACE TRACEONLY EXPLAIN STATISTICS;

-- 测试查询
SELECT * FROM YOUR_TABLE
WHERE TO_CHAR(MEM_ACCT_CODE) LIKE '123%';

-- 查看执行计划中的：
-- - Operation 应为 INDEX RANGE SCAN
-- - Cost 应明显低于全表扫描
-- - Consistent gets 应明显减少
```

---

## 7. 假设与决策

| 假设项 | 决策 | 备注 |
|---|---|---|
| 表名 | `YOUR_TABLE`（占位符，需替换） | 实际执行时替换为真实表名 |
| 索引名 | `IDX_MEM_ACCT_CODE_CHAR` | 可按命名规范调整，如 `IDX_表名_字段_CHAR` |
| 格式参数 | 默认无格式（`TO_CHAR(col)`） | 如需定长格式，按 5.3 节调整 |
| NULL 处理 | 默认不特殊处理 | 如字段可为空且需包含，按 5.2 节调整 |
| 大表处理 | 默认非 ONLINE | 千万级以上建议加 ONLINE |
| NOLOGGING | 默认使用 | 生产环境需评估备份策略 |
| 表空间 | `YOUR_INDEX_TS`（占位符） | 替换为实际索引表空间 |

---

## 8. 执行顺序总览

```
1. 环境检查（表结构、权限、数据量）
        │
        ▼
2. 权限确认（QUERY REWRITE）
        │
        ▼
3. 创建函数索引
   │   CREATE INDEX ... ON TABLE(TO_CHAR(MEM_ACCT_CODE))
        │
        ▼
4. 验证索引有效性
   │   - USER_INDEXES 状态检查
   │   - USER_IND_EXPRESSIONS 表达式检查
   │   - EXPLAIN PLAN 执行计划验证
        │
        ▼
5. 收集统计信息（如需要）
        │
        ▼
6. 性能对比测试
        │
        ▼
7. 上线确认
```
