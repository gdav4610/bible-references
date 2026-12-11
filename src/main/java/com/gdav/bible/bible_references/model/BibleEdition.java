package com.gdav.bible.bible_references.model;

/**
 * Edición del texto bíblico, con su identificador en la tabla {@code bible_verses}.
 *
 * <p>Traduce el parámetro {@code includeLXX} de la API: {@code null} y {@code false} designan
 * la misma edición, de modo que nunca ocupan dos entradas de caché distintas.
 */
public enum BibleEdition {

    /** Texto por defecto. */
    DEFAULT(1),
    /** Septuaginta. */
    LXX(2);

    private final int id;

    BibleEdition(int id) {
        this.id = id;
    }

    /** Identificador de biblia en base de datos. */
    public int id() {
        return id;
    }

    public static BibleEdition of(Boolean includeLxx) {
        return Boolean.TRUE.equals(includeLxx) ? LXX : DEFAULT;
    }
}
