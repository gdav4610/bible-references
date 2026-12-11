-- Esquema mínimo para BibleSearchPostgresTest: solo las tablas y columnas que usa la búsqueda.
-- La función f_unaccent y el índice NO se definen aquí: se ejecutan los scripts reales de docs/sql.
CREATE SCHEMA bible_schema;

CREATE TABLE bible_schema.bible_verses (
    id_bible integer NOT NULL,
    id_book  integer NOT NULL,
    chapter  integer NOT NULL,
    verse    integer NOT NULL,
    text     text,
    PRIMARY KEY (id_bible, id_book, chapter, verse)
);

CREATE TABLE bible_schema.bible_word_references (
    id_word_reference   integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_bible            integer,
    id_book             integer,
    chapter             integer,
    verse               integer,
    inflection_word     text,
    translated_word     text,
    transliterated_word text,
    strong_number       text,
    appearance_in_verse integer,
    source              text
);

INSERT INTO bible_schema.bible_verses VALUES
    (1, 1, 1, 1, 'En el principio creó Dios los cielos y la tierra.'),
    (1, 1, 1, 2, 'Y el Espíritu de Dios se movía sobre las aguas.'),
    (1, 1, 1, 3, 'Y dijo Dios: Sea la luz; y fue la luz.'),
    (1, 2, 1, 1, 'Estos son los nombres de los hijos de Israel.'),
    (2, 1, 1, 1, 'Dios en otra edición, que la búsqueda no debe devolver.');

INSERT INTO bible_schema.bible_word_references
    (id_bible, id_book, chapter, verse, translated_word, strong_number, appearance_in_verse) VALUES
    (1, 1, 1, 1, 'creó',      'H1254', 2),
    (1, 1, 1, 1, 'principio', 'H7225', 1),
    (1, 1, 1, 1, 'Dios',      'H430',  3),
    (1, 1, 1, 2, 'Espíritu',  'H7307', 1);
