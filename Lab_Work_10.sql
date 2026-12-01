LABORATORY WORK №10

-- 3.1 SETUP: CREATE TEST TABLES AND INSERT TEST DATA

DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS accounts;

CREATE TABLE accounts (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    balance DECIMAL(10, 2) DEFAULT 0.00
);

CREATE TABLE products (
    id SERIAL PRIMARY KEY,
    shop VARCHAR(100) NOT NULL,
    product VARCHAR(100) NOT NULL,
    price DECIMAL(10, 2) NOT NULL
);

INSERT INTO accounts (name, balance) VALUES
    ('Alice', 1000.00),
    ('Bob', 500.00),
    ('Wally', 750.00);

INSERT INTO products (shop, product, price) VALUES
    ('Joe''s Shop', 'Coke', 2.50),
    ('Joe''s Shop', 'Pepsi', 3.00);

SELECT * FROM accounts ORDER BY id;
SELECT * FROM products ORDER BY id;


-- ============================================================
-- 3.2 TASK 1: BASIC TRANSACTION WITH COMMIT
-- ============================================================

BEGIN;

UPDATE accounts
SET balance = balance - 100.00
WHERE name = 'Alice';

UPDATE accounts
SET balance = balance + 100.00
WHERE name = 'Bob';

COMMIT;

SELECT name, balance
FROM accounts
WHERE name IN ('Alice', 'Bob')
ORDER BY name;

/*
Answers:
a) Alice: 900.00; Bob: 600.00.
b) Both UPDATE statements must be one transaction so the transfer is atomic.
   Either both changes are committed, or neither change is applied.
c) Without a transaction, a crash between the statements could leave Alice's
   money deducted while Bob has not received it. This would cause inconsistency.
*/


-- ============================================================
-- 3.3 TASK 2: USING ROLLBACK
-- ============================================================

BEGIN;

UPDATE accounts
SET balance = balance - 500.00
WHERE name = 'Alice';

-- Alice's temporary balance inside this transaction is 400.00.
SELECT * FROM accounts WHERE name = 'Alice';

ROLLBACK;

-- The original balance is restored to 900.00.
SELECT * FROM accounts WHERE name = 'Alice';

/*
Answers:
a) After UPDATE and before ROLLBACK: 400.00.
b) After ROLLBACK: 900.00.
c) ROLLBACK is useful when an operation has an incorrect value, violates a
   business rule, fails validation, or must be cancelled after an error.
*/


-- ============================================================
-- 3.4 TASK 3: WORKING WITH SAVEPOINTS
-- ============================================================

BEGIN;

UPDATE accounts
SET balance = balance - 100.00
WHERE name = 'Alice';

SAVEPOINT my_savepoint;

UPDATE accounts
SET balance = balance + 100.00
WHERE name = 'Bob';

-- The credit to Bob is undone, but the earlier Alice update remains.
ROLLBACK TO my_savepoint;

UPDATE accounts
SET balance = balance + 100.00
WHERE name = 'Wally';

COMMIT;

SELECT name, balance
FROM accounts
ORDER BY id;

/*
Answers:
a) Alice: 800.00; Bob: 600.00; Wally: 850.00.
b) Bob was temporarily credited inside the transaction, but that change was
   undone by ROLLBACK TO my_savepoint. Therefore, Bob's final balance is 600.00.
c) SAVEPOINT allows part of a transaction to be undone without cancelling
   all earlier successful operations in that transaction.
*/


-- ============================================================
-- 3.5 TASK 4: ISOLATION LEVEL DEMONSTRATION
-- ============================================================

DELETE FROM products WHERE shop = 'Joe''s Shop';

INSERT INTO products (shop, product, price) VALUES
    ('Joe''s Shop', 'Coke', 2.50),
    ('Joe''s Shop', 'Pepsi', 3.00);

SELECT * FROM products WHERE shop = 'Joe''s Shop' ORDER BY id;

/*
SCENARIO A: READ COMMITTED

SESSION 1:
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
SELECT * FROM products WHERE shop = 'Joe''s Shop' ORDER BY id;
-- Keep this transaction open. Now run SESSION 2.

SESSION 2:
BEGIN;
DELETE FROM products WHERE shop = 'Joe''s Shop';
INSERT INTO products (shop, product, price)
VALUES ('Joe''s Shop', 'Fanta', 3.50);
COMMIT;

SESSION 1:
SELECT * FROM products WHERE shop = 'Joe''s Shop' ORDER BY id;
COMMIT;

Expected result:
- First SELECT in Session 1: Coke and Pepsi.
- Second SELECT in Session 1: Fanta.
READ COMMITTED takes a new snapshot for each statement, so the second SELECT
can see the changes committed by Session 2.

SCENARIO B: SERIALIZABLE

Reset the products to Coke and Pepsi before repeating the scenario.

SESSION 1:
BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SELECT * FROM products WHERE shop = 'Joe''s Shop' ORDER BY id;
-- Keep the transaction open.

SESSION 2:
BEGIN;
DELETE FROM products WHERE shop = 'Joe''s Shop';
INSERT INTO products (shop, product, price)
VALUES ('Joe''s Shop', 'Fanta', 3.50);
COMMIT;

SESSION 1:
SELECT * FROM products WHERE shop = 'Joe''s Shop' ORDER BY id;
COMMIT;

Expected result:
Session 1 continues to see the snapshot containing Coke and Pepsi.
In PostgreSQL, SERIALIZABLE may also report a serialization failure in more
complex concurrent situations; applications should be prepared to retry.

Answers:
a) In READ COMMITTED, Session 1 first sees Coke and Pepsi, then sees Fanta
   after Session 2 commits.
b) In SERIALIZABLE, Session 1 works with a consistent transaction snapshot
   and does not see Fanta in its later SELECT.
c) READ COMMITTED obtains a fresh snapshot for each statement. SERIALIZABLE
   provides the strongest isolation and makes committed concurrent results
   equivalent to some serial execution order.
*/


-- ============================================================
-- 3.6 TASK 5: PHANTOM READ DEMONSTRATION
-- ============================================================

/*
Reset data before the demonstration if necessary:
DELETE FROM products WHERE shop = 'Joe''s Shop';
INSERT INTO products (shop, product, price) VALUES
    ('Joe''s Shop', 'Coke', 2.50),
    ('Joe''s Shop', 'Pepsi', 3.00);

SESSION 1:
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT MAX(price), MIN(price)
FROM products
WHERE shop = 'Joe''s Shop';
-- Expected: MAX = 3.00, MIN = 2.50.
-- Now run Session 2.

SESSION 2:
BEGIN;
INSERT INTO products (shop, product, price)
VALUES ('Joe''s Shop', 'Sprite', 4.00);
COMMIT;

SESSION 1:
SELECT MAX(price), MIN(price)
FROM products
WHERE shop = 'Joe''s Shop';
-- In PostgreSQL REPEATABLE READ, the result remains MAX = 3.00, MIN = 2.50.
COMMIT;

Answers:
a) No. In PostgreSQL, Session 1 does not see the newly inserted Sprite within
   its REPEATABLE READ transaction.
b) A phantom read occurs when repeating a query with the same condition returns
   a different set of rows because another transaction inserted or deleted
   matching rows.
c) SERIALIZABLE prevents phantom-read anomalies. PostgreSQL REPEATABLE READ
   also uses a stable snapshot and prevents this phenomenon in PostgreSQL.
*/


-- ============================================================
-- 3.7 TASK 6: DIRTY READ DEMONSTRATION
-- Requires two separate sessions.
-- ============================================================

/*
Make sure a product named Fanta exists before starting:
INSERT INTO products (shop, product, price)
VALUES ('Joe''s Shop', 'Fanta', 3.50);

SESSION 1:
BEGIN TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
SELECT * FROM products WHERE shop = 'Joe''s Shop' ORDER BY id;
-- Now run the UPDATE in Session 2, but do not commit it.

SESSION 2:
BEGIN;
UPDATE products
SET price = 99.99
WHERE product = 'Fanta';
-- Do not commit yet. Tell Session 1 to run its SELECT again.

SESSION 1:
SELECT * FROM products WHERE shop = 'Joe''s Shop' ORDER BY id;
-- Then Session 2 runs ROLLBACK.

SESSION 2:
ROLLBACK;

SESSION 1:
SELECT * FROM products WHERE shop = 'Joe''s Shop' ORDER BY id;
COMMIT;

Expected PostgreSQL behavior:
Session 1 never sees the uncommitted price 99.99. PostgreSQL treats
READ UNCOMMITTED as READ COMMITTED, so dirty reads are not allowed.

Answers:
a) No. PostgreSQL does not expose another transaction's uncommitted changes.
   Seeing a value that is later rolled back could cause incorrect decisions.
b) A dirty read is reading data written by another transaction before it commits.
c) READ UNCOMMITTED should generally be avoided because it permits dirty reads
   in systems that implement it. In PostgreSQL it behaves like READ COMMITTED.
*/


-- ============================================================
-- 4. INDEPENDENT EXERCISES
-- ============================================================

-- ------------------------------------------------------------
-- EXERCISE 1: TRANSFER $200 FROM BOB TO WALLY IF FUNDS ARE SUFFICIENT
-- ------------------------------------------------------------

-- This DO block locks Bob's row and checks the balance before transferring.
DO $$
DECLARE
    bob_balance DECIMAL(10, 2);
BEGIN
    SELECT balance
    INTO bob_balance
    FROM accounts
    WHERE name = 'Bob'
    FOR UPDATE;

    IF bob_balance IS NULL THEN
        RAISE EXCEPTION 'Account Bob was not found';
    END IF;

    IF bob_balance < 200.00 THEN
        RAISE EXCEPTION 'Insufficient funds in Bob account';
    END IF;

    UPDATE accounts
    SET balance = balance - 200.00
    WHERE name = 'Bob';

    UPDATE accounts
    SET balance = balance + 200.00
    WHERE name = 'Wally';

    RAISE NOTICE 'Transfer of 200.00 completed successfully';
END
$$;

SELECT name, balance
FROM accounts
WHERE name IN ('Bob', 'Wally')
ORDER BY name;

/*
Explanation:
SELECT ... FOR UPDATE locks Bob's account row while the balance is checked.
If the balance is insufficient, the exception cancels the DO block and its
changes. Otherwise, both account updates are completed together.
*/


-- ------------------------------------------------------------
-- EXERCISE 2: MULTIPLE SAVEPOINTS
-- ------------------------------------------------------------

BEGIN;

INSERT INTO products (shop, product, price)
VALUES ('Test Shop', 'Test Product', 10.00);

SAVEPOINT first_savepoint;

UPDATE products
SET price = 15.00
WHERE shop = 'Test Shop' AND product = 'Test Product';

SAVEPOINT second_savepoint;

DELETE FROM products
WHERE shop = 'Test Shop' AND product = 'Test Product';

-- Undo the UPDATE and DELETE, returning to the state after the INSERT.
ROLLBACK TO first_savepoint;

COMMIT;

SELECT *
FROM products
WHERE shop = 'Test Shop' AND product = 'Test Product';

/*
Final state:
The product exists in Test Shop with price 10.00.
The UPDATE to 15.00 and the DELETE were rolled back.
*/


-- ------------------------------------------------------------
-- EXERCISE 3: TWO USERS WITHDRAW FROM THE SAME ACCOUNT
-- Requires two separate sessions.
-- ------------------------------------------------------------

-- Run once before the demonstration:
INSERT INTO accounts (name, balance)
VALUES ('SharedAccount', 500.00);

-- SCENARIO A: READ COMMITTED
/*
SESSION 1:
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
UPDATE accounts
SET balance = balance - 400.00
WHERE name = 'SharedAccount' AND balance >= 400.00
RETURNING balance;
-- Keep the transaction open; do not commit yet.

SESSION 2:
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
UPDATE accounts
SET balance = balance - 400.00
WHERE name = 'SharedAccount' AND balance >= 400.00
RETURNING balance;
-- This statement waits for Session 1 because the row is locked.

SESSION 1:
COMMIT;

SESSION 2:
-- After Session 1 commits, PostgreSQL rechecks the WHERE condition.
-- The balance is now 100.00, so Session 2 updates zero rows.
COMMIT;

SELECT balance FROM accounts WHERE name = 'SharedAccount';
Expected final balance: 100.00. Only one withdrawal succeeds.

-- SCENARIO B: SERIALIZABLE
Reset the balance before this scenario:
UPDATE accounts SET balance = 500.00 WHERE name = 'SharedAccount';

SESSION 1:
BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SELECT balance FROM accounts WHERE name = 'SharedAccount';
-- Continue with the withdrawal:
UPDATE accounts
SET balance = balance - 400.00
WHERE name = 'SharedAccount' AND balance >= 400.00;
-- Keep the transaction open.

SESSION 2:
BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SELECT balance FROM accounts WHERE name = 'SharedAccount';
UPDATE accounts
SET balance = balance - 400.00
WHERE name = 'SharedAccount' AND balance >= 400.00;
-- Depending on the interleaving, PostgreSQL may wait and/or abort a
-- transaction with a serialization error.

Commit or handle the serialization error in each session.
If a serialization error occurs, roll back and retry the whole transaction.

Explanation:
The balance condition prevents an overdraft. Row locking and transaction
isolation prevent both users from successfully withdrawing 400 from a balance
of 500. SERIALIZABLE can reject a transaction that cannot be safely serialized.
*/


-- ------------------------------------------------------------
-- EXERCISE 4: SELLS(shop, product, price) AND MAX < MIN ANOMALY
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS sells (
    shop VARCHAR(100) NOT NULL,
    product VARCHAR(100) NOT NULL,
    price DECIMAL(10, 2) NOT NULL
);

DELETE FROM sells;

INSERT INTO sells (shop, product, price) VALUES
    ('Shop A', 'Product 1', 100.00),
    ('Shop A', 'Product 2', 200.00);

SELECT * FROM sells ORDER BY product;

/*
The MAX < MIN anomaly can be demonstrated with two sessions.

Initial values:
Product 1 = 10.00
Product 2 = 20.00

SESSION 1 (SALLY, WITHOUT A TRANSACTION):
SELECT MAX(price) FROM sells;
-- Sally sees 20.00. Pause here.

SESSION 2 (JOE, WITHOUT A TRANSACTION):
UPDATE sells SET price = 30.00 WHERE product = 'Product 1';
UPDATE sells SET price = 40.00 WHERE product = 'Product 2';

SESSION 1 (SALLY):
SELECT MIN(price) FROM sells;
-- Sally sees 30.00.

Sally combines MAX = 20.00 from the first query and MIN = 30.00 from the
second query. Therefore, MAX < MIN, even though this cannot be true for one
consistent snapshot of the table. Sally has combined results from two
different database states.

To prepare this exact example, reset the data before the sessions:
DELETE FROM sells;
INSERT INTO sells (shop, product, price) VALUES
    ('Shop A', 'Product 1', 10.00),
    ('Shop A', 'Product 2', 20.00).


/*
TRANSACTION-BASED SOLUTION:
Joe should update both prices in one transaction:

BEGIN;
UPDATE sells SET price = 30.00 WHERE product = 'Product 1';
UPDATE sells SET price = 40.00 WHERE product = 'Product 2';
COMMIT;

Sally should read both aggregates in one statement, or use a transaction with
a consistent snapshot:

BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT MAX(price) FROM sells;
-- After Joe's transaction commits, repeat the query:
SELECT MIN(price) FROM sells;
COMMIT;

With REPEATABLE READ, Sally sees the same snapshot in both queries and cannot
combine values from different database states.
*/


-- ============================================================
-- 5. QUESTIONS FOR SELF-ASSESSMENT
-- ============================================================

/*
1. Explain each ACID property with a practical example.

Atomicity: All operations in a transaction succeed or none do. For example,
a bank transfer must debit one account and credit another together.
Consistency: A transaction preserves database rules, such as constraints
and valid account balances.
Isolation: Concurrent transactions do not interfere in a way that produces
invalid results.
Durability: After COMMIT, changes remain stored even after a system restart.

2. What is the difference between COMMIT and ROLLBACK?

COMMIT permanently saves the transaction's changes. ROLLBACK cancels
uncommitted changes and restores the previous state.

3. When would you use a SAVEPOINT instead of a full ROLLBACK?

A SAVEPOINT is useful when only part of a transaction must be undone while
keeping earlier successful operations.

4. Compare and contrast the four SQL isolation levels.

READ UNCOMMITTED is the weakest level and may allow dirty reads in systems
that support them. PostgreSQL treats it as READ COMMITTED.
READ COMMITTED sees only committed data and takes a new snapshot for each
statement.
REPEATABLE READ keeps a stable snapshot during the transaction. PostgreSQL
also prevents phantom reads at this level.
SERIALIZABLE is the strictest level and guarantees behavior equivalent to
serial execution, although transactions may need to be retried.

5. What is a dirty read and which isolation level allows it?

A dirty read occurs when a transaction reads another transaction's
uncommitted changes. READ UNCOMMITTED can allow it in some DBMSs.
PostgreSQL does not allow dirty reads.

6. What is a non-repeatable read? Give an example scenario.

A non-repeatable read occurs when a transaction reads a row, another
transaction changes and commits it, and the first transaction reads the
same row again and gets a different value.

7. What is a phantom read? Which isolation levels prevent it?

A phantom read occurs when repeating a query returns a different set of rows
because another transaction inserted or deleted matching rows.
SERIALIZABLE prevents phantom reads. PostgreSQL REPEATABLE READ also prevents
them through its snapshot implementation.

8. Why might you choose READ COMMITTED over SERIALIZABLE in a high-traffic
application?

READ COMMITTED usually allows greater concurrency and fewer serialization
failures. It can be faster for workloads that do not require the strongest
isolation, provided the application handles concurrency correctly.

9. Explain how transactions help maintain database consistency during
concurrent access.

Transactions group related operations, isolate concurrent work, and allow
changes to be committed or rolled back as a unit. Isolation levels and locks
help prevent conflicting operations from corrupting data.

10. What happens to uncommitted changes if the database system crashes?

Uncommitted changes are rolled back during recovery. Committed changes are
protected by the database's durability mechanisms.
*/
