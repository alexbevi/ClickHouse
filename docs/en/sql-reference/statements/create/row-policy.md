---
description: 'Documentation for Row Policy'
sidebar_label: 'ROW POLICY'
sidebar_position: 41
slug: /sql-reference/statements/create/row-policy
title: 'CREATE ROW POLICY'
doc_type: 'reference'
---

Creates a [row policy](../../../guides/sre/user-management/index.md#row-policy-management), i.e. a filter used to determine which rows a user can read from a table.

:::tip
Row policies make sense only for users with readonly access. If a user can modify a table or copy partitions between tables, it defeats the restrictions of row policies.
:::

Syntax:

```sql
CREATE [ROW] POLICY [IF NOT EXISTS | OR REPLACE] policy_name1 [ON CLUSTER cluster_name1] ON [db1.]table1|db1.*
        [, policy_name2 [ON CLUSTER cluster_name2] ON [db2.]table2|db2.* ...]
    [IN access_storage_type]
    [FOR SELECT] USING condition
    [AS {PERMISSIVE | RESTRICTIVE}]
    [TO {role1 [, role2 ...] | ALL | ALL EXCEPT role1 [, role2 ...]}]
```

## USING Clause {#using-clause}

Allows specifying a condition to filter rows. A user will see a row if the condition is calculated to non-zero for the row.

## TO Clause {#to-clause}

In the `TO` section you can provide a list of users and roles this policy should work for. For example, `CREATE ROW POLICY ... TO accountant, john@localhost`.

Keyword `ALL` means all the ClickHouse users, including current user. Keyword `ALL EXCEPT` allows excluding some users from the all users list, for example, `CREATE ROW POLICY ... TO ALL EXCEPT accountant, john@localhost`

## AS Clause {#as-clause}

It's allowed to have more than one policy enabled on the same table for the same user at one time. So we need a way to combine the conditions from multiple policies.

By default, policies are combined using the boolean `OR` operator. For example, the following policies:

```sql
CREATE ROW POLICY pol1 ON mydb.table1 USING b=1 TO mira, peter
CREATE ROW POLICY pol2 ON mydb.table1 USING c=2 TO peter, antonio
```

enable the user `peter` to see rows with either `b=1` or `c=2`.

The `AS` clause specifies how policies should be combined with other policies. Policies can be either permissive or restrictive. By default, policies are permissive, which means they are combined using the boolean `OR` operator.

A policy can be defined as restrictive as an alternative. Restrictive policies are combined using the boolean `AND` operator.

Here is the general formula:

```text
row_is_visible = (one or more of the permissive policies' conditions are non-zero) AND
                 (all of the restrictive policies's conditions are non-zero)
```

For example, the following policies:

```sql
CREATE ROW POLICY pol1 ON mydb.table1 USING b=1 TO mira, peter
CREATE ROW POLICY pol2 ON mydb.table1 USING c=2 AS RESTRICTIVE TO peter, antonio
```

enable the user `peter` to see rows only if both `b=1` AND `c=2`.

Database policies are combined with table policies.

For example, the following policies:

```sql
CREATE ROW POLICY pol1 ON mydb.* USING b=1 TO mira, peter
CREATE ROW POLICY pol2 ON mydb.table1 USING c=2 AS RESTRICTIVE TO peter, antonio
```

enable the user `peter` to see table1 rows only if both `b=1` AND `c=2`, although
any other table in mydb would have only `b=1` policy applied for the user.

## Tables with a blending table engine {#blending-table-engines}

Some table engines do not store their own data: a table with such an engine reads rows from other
tables, possibly on other servers, or routes reads and writes to them. These are called *blending*
engines: `Distributed`, `Merge`, `Buffer`, `View`, `MaterializedView`, `WindowView`, `Dictionary`,
`Alias` and `TimeSeries`.

Row policies do not compose reliably across a blending engine, because the filter is attached to one
table name while the data is actually read from another one. A row policy defined on such a table is
therefore **not** a security boundary:

- A row policy defined on a `Distributed` table is not applied at all. The query is sent to the shards,
  and only the row policies of the underlying tables are applied there.
- A row policy defined on the destination table of a `Buffer` table, or on the target table of a
  materialized view, is not applied when the same data is read through the `Buffer` table or through
  the materialized view.
- A row policy defined on a `Merge` table does not restrict the underlying tables: a user who is
  granted `SELECT` on them can read them directly, without the filter.

For this reason, creating or altering a row policy for a table with a blending engine is rejected:

```sql
CREATE TABLE mydb.local (a UInt32) ENGINE = MergeTree ORDER BY a;
CREATE TABLE mydb.dist (a UInt32) ENGINE = Distributed(cluster, mydb, local);

CREATE ROW POLICY filter ON mydb.dist USING a < 1000 TO accountant;
```

```text
Received exception:
Code: 36. DB::Exception: Table `mydb`.`dist` has the Distributed engine, which does not store its own
data but reads it from other tables, so a row policy on this table is not enforced reliably and is not
a security boundary. ...
```

Define the row policy on the tables which store the data instead, and grant `SELECT` on the blending
table only to the users which are allowed to see all of its rows:

```sql
CREATE ROW POLICY filter ON mydb.local USING a < 1000 TO accountant;
```

If you understand the consequences and still want to create such a policy, enable the
[`allow_suspicious_row_policies_with_blending_engines`](/operations/settings/settings#allow_suspicious_row_policies_with_blending_engines)
setting:

```sql
SET allow_suspicious_row_policies_with_blending_engines = 1;
```

:::note
The check is performed only for `CREATE ROW POLICY` and `ALTER ROW POLICY` queries which name a
single existing table. Row policies which already exist, and policies created for all tables of a
database (`ON db.*`), are not affected: such a policy still applies to a table with a blending
engine, with the limitations described above.
:::

## ON CLUSTER Clause {#on-cluster-clause}

Allows creating row policies on a cluster, see [Distributed DDL](../../../sql-reference/distributed-ddl.md).

## Examples {#examples}

`CREATE ROW POLICY filter1 ON mydb.mytable USING a<1000 TO accountant, john@localhost`

`CREATE ROW POLICY filter2 ON mydb.mytable USING a<1000 AND b=5 TO ALL EXCEPT mira`

`CREATE ROW POLICY filter3 ON mydb.mytable USING 1 TO admin`

`CREATE ROW POLICY filter4 ON mydb.* USING 1 TO admin`
