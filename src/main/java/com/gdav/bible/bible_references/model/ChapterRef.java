package com.gdav.bible.bible_references.model;

import java.util.Objects;
import java.util.Set;

/**
 * Un capítulo —o un versículo suelto— pedido a la API, en el vocabulario del dominio.
 *
 * <p>Reúne dos reglas que consumen a la vez el servicio (caché en memoria) y el controlador
 * ({@code Cache-Control} que obedece CloudFront), y que por eso no pueden vivir en ninguno de
 * los dos ni en {@code config}:
 * <ul>
 *   <li>qué edición se pide ({@link BibleEdition}), y</li>
 *   <li>qué capítulos son lo bastante populares para cachearse, en memoria y en el borde.
 *       Comparten lista a propósito: añadir uno es tocar un único sitio, sin reconfigurar
 *       CloudFront.</li>
 * </ul>
 *
 * <p>Como el servicio lo recibe como parámetro, {@code @Cacheable} lo usa con
 * {@code #ref.cacheKey()} y {@code #ref.isCacheable()}: sin {@code T(...)} ni referencias a
 * beans por nombre, que el compilador no ve y un renombrado rompe en tiempo de ejecución.
 */
public record ChapterRef(BibleEdition edition, int idBook, int chapter, Integer idVerse) {

    /** Capítulos completos que se cachean. El resto sale con {@code no-store}. */
    private static final Set<ChapterRef> CACHEABLES = Set.of(
            new ChapterRef(BibleEdition.DEFAULT, 1, 1, null),    // Génesis 1
            new ChapterRef(BibleEdition.DEFAULT, 1, 2, null),    // Génesis 2
            new ChapterRef(BibleEdition.DEFAULT, 1, 3, null),    // Génesis 3
            new ChapterRef(BibleEdition.DEFAULT, 1, 15, null),   // Génesis 15
            new ChapterRef(BibleEdition.DEFAULT, 2, 3, null),    // Éxodo 3
            new ChapterRef(BibleEdition.DEFAULT, 40, 1, null),   // Mateo 1
            new ChapterRef(BibleEdition.DEFAULT, 43, 1, null),   // Juan 1
            new ChapterRef(BibleEdition.DEFAULT, 43, 3, null),   // Juan 3
            new ChapterRef(BibleEdition.DEFAULT, 66, 1, null));  // Apocalipsis 1

    public ChapterRef {
        Objects.requireNonNull(edition, "edition");
    }

    /** Construye la referencia a partir de los parámetros tal como llegan por HTTP. */
    public static ChapterRef of(int idBook, int chapter, Integer idVerse, Boolean includeLxx) {
        return new ChapterRef(BibleEdition.of(includeLxx), idBook, chapter, idVerse);
    }

    /**
     * Clave de la caché {@code chapters}: {@code idBible_idBook_chapter_idVerse}. Usa el id de
     * biblia, no {@code includeLxx}, para que {@code null} y {@code false} compartan entrada.
     */
    public String cacheKey() {
        return edition.id() + "_" + idBook + "_" + chapter + "_" + idVerse;
    }

    public boolean isCacheable() {
        return CACHEABLES.contains(this);
    }
}
