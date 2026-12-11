package com.gdav.bible.bible_references.config;

import com.github.benmanes.caffeine.cache.Caffeine;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.cache.autoconfigure.CacheManagerCustomizer;
import org.springframework.cache.caffeine.CaffeineCacheManager;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * Tope propio para la caché {@code strongDetails}.
 *
 * <p>Spring Boot aplica un único {@code spring.cache.caffeine.spec} a todas las cachés. Para
 * {@code chapters} y {@code strongStats} basta: lo que entra lo acota una lista cerrada (9
 * capítulos, 3 códigos). {@code strongDetails} no: su condición solo mira el código, y cada
 * combinación real de {@code transliteratedWord}, {@code translatedWord} e {@code idBook} de
 * los tres códigos populares ocupa una entrada de hasta ~0,7 MB
 * ({@code MAX_DETAIL_KEYWORDS}). Con el tope común de 500, un cliente que recorriera esas
 * combinaciones podía llenar la caché de una instancia y desalojar los detalles realmente
 * populares (hallazgo del /nfr-review del 2026-12-02).
 *
 * <p>Una petición sin coincidencias no cuenta: responde 404 y las excepciones no se cachean.
 */
@Configuration(proxyBeanMethods = false)
public class CacheConfig {

    @Bean
    CacheManagerCustomizer<CaffeineCacheManager> strongDetailsCacheSpec(
            @Value("${app.cache.strong-details-spec}") String spec) {
        return cacheManager -> cacheManager.registerCustomCache("strongDetails", Caffeine.from(spec).build());
    }
}
