-- The tables of tests/sql/tables.sql, as SQLite has them: tools/checks/queries.py puts them in
-- tests/programs/sqlite_queries.vex.
create table books (
    id integer primary key,
    title text not null,
    subtitle text,
    page_count integer not null,
    price numeric not null
);
insert into books (title, subtitle, page_count, price) values
    ('Dune', null, 612, 12.50),
    ('Notes', 'Draft', 150, 5.00),
    ('Under 100%_!', 'Dreams', 201, 9.99),
    ('1000 days', 'draft', 90, 10.50);

create table loans (
    id integer primary key,
    copy blob not null,
    rate real not null,
    fee numeric,
    returned integer not null,
    due text not null,
    opens text,
    printed text not null,
    lent_at text not null
);
insert into loans values
    (1, x'005cff', 0.5, null, 0, '2027-01-31', '09:30:00', '2027-01-31T09:30:00', '2026-12-28T09:30:00.250000Z'),
    (3, x'005cff', 0.5, 3.00, 0, '2027-01-31', '09:30:00', '2027-01-31T09:30:00', '2026-12-28T09:30:00.250000Z');

create table "order" ("group" integer not null, "a' b" integer);
insert into "order" values (1, null), (1, 7), (2, 1);
