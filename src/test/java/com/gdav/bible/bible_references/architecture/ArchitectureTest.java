package com.gdav.bible.bible_references.architecture;

import com.tngtech.archunit.base.DescribedPredicate;
import com.tngtech.archunit.core.domain.JavaAnnotation;
import com.tngtech.archunit.core.domain.JavaClass;
import com.tngtech.archunit.core.domain.JavaMethod;
import com.tngtech.archunit.core.domain.JavaParameterizedType;
import com.tngtech.archunit.core.domain.JavaType;
import com.tngtech.archunit.core.importer.ImportOption;
import com.tngtech.archunit.junit.AnalyzeClasses;
import com.tngtech.archunit.junit.ArchTest;
import com.tngtech.archunit.lang.ArchCondition;
import com.tngtech.archunit.lang.ArchRule;
import com.tngtech.archunit.lang.ConditionEvents;
import com.tngtech.archunit.lang.SimpleConditionEvent;
import org.springframework.stereotype.Service;
import org.springframework.web.bind.annotation.ControllerAdvice;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

import static com.tngtech.archunit.core.domain.JavaClass.Predicates.assignableTo;
import static com.tngtech.archunit.core.domain.properties.CanBeAnnotated.Predicates.annotatedWith;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.classes;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.methods;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noMethods;
import static com.tngtech.archunit.library.Architectures.layeredArchitecture;
import static com.tngtech.archunit.library.GeneralCodingRules.NO_CLASSES_SHOULD_ACCESS_STANDARD_STREAMS;
import static com.tngtech.archunit.library.GeneralCodingRules.NO_CLASSES_SHOULD_USE_FIELD_INJECTION;
import static com.tngtech.archunit.library.GeneralCodingRules.NO_CLASSES_SHOULD_USE_JAVA_UTIL_LOGGING;
import static com.tngtech.archunit.library.GeneralCodingRules.THROW_GENERIC_EXCEPTIONS;
import static com.tngtech.archunit.library.freeze.FreezingArchRule.freeze;

/**
 * Reglas de la skill {@code spring-nfr:spring-conventions} convertidas en tests.
 *
 * <p>Una regla escrita en un documento se puede pasar por alto; una que rompe el build no.
 * Cada {@code because} cita la regla de la skill para que el mensaje de fallo diga qué
 * hacer, no solo qué está mal.
 *
 * <p>Las reglas envueltas en {@code freeze(...)} tenían infracciones previas a este test: se
 * registran en {@code src/test/resources/archunit-store} y solo fallan las nuevas.
 */
@AnalyzeClasses(packages = ArchitectureTest.ROOT, importOptions = ImportOption.DoNotIncludeTests.class)
class ArchitectureTest {

    static final String ROOT = "com.gdav.bible.bible_references";

    // ---------------------------------------------------------------- Capas (regla 1)

    @ArchTest
    static final ArchRule capas_en_un_solo_sentido = layeredArchitecture()
            .consideringOnlyDependenciesInLayers()
            .layer("Controller").definedBy(ROOT + ".controller..")
            .layer("Service").definedBy(ROOT + ".service..")
            .layer("Repository").definedBy(ROOT + ".repository..")
            .whereLayer("Controller").mayNotBeAccessedByAnyLayer()
            .whereLayer("Service").mayOnlyBeAccessedByLayers("Controller")
            .whereLayer("Repository").mayOnlyBeAccessedByLayers("Service")
            .because("regla 1: la dependencia va en un solo sentido, controller → service → repository");

    @ArchTest
    static final ArchRule el_dominio_no_depende_de_config = noClasses()
            .that().resideInAnyPackage(ROOT + ".service..", ROOT + ".model..", ROOT + ".repository..",
                    ROOT + ".mapper..", ROOT + ".exception..")
            .should().dependOnClassesThat().resideInAPackage(ROOT + ".config..")
            .because("regla 1: si config y service necesitan la misma regla, extraerla a un tipo de model");

    @ArchTest
    static final ArchRule sin_dependencias_ocultas_en_spel = methods()
            .should(new ArchCondition<JavaMethod>("no referenciar clases (T(...)) ni beans (@nombre) en SpEL") {
                @Override
                public void check(JavaMethod method, ConditionEvents events) {
                    for (JavaAnnotation<JavaMethod> annotation : method.getAnnotations()) {
                        boolean deCache = annotation.getRawType().getPackageName()
                                .equals("org.springframework.cache.annotation");
                        for (Map.Entry<String, Object> property : annotation.getProperties().entrySet()) {
                            String donde = " en @" + annotation.getRawType().getSimpleName() + "." + property.getKey();
                            // Solo textos: String.valueOf de un String[] da "[Ljava.lang.String;@6d1e..."
                            // y ese hash parecía una referencia a bean (falso positivo intermitente).
                            for (String valor : textos(property.getValue())) {
                                if (valor.contains("T(com.gdav")) {
                                    events.add(SimpleConditionEvent.violated(method,
                                            method.getFullName() + " usa T(com.gdav...)" + donde));
                                }
                                if (deCache && REFERENCIA_A_BEAN.matcher(valor).find()) {
                                    events.add(SimpleConditionEvent.violated(method,
                                            method.getFullName() + " referencia un bean por nombre" + donde));
                                }
                            }
                        }
                    }
                }
            })
            .because("regla 1: la dependencia sigue existiendo y el compilador deja de verla;"
                    + " pasar un value object de model y usar sus métodos (#ref.isCacheable())");

    private static java.util.List<String> textos(Object valor) {
        if (valor instanceof String s) {
            return java.util.List.of(s);
        }
        if (valor instanceof String[] array) {
            return java.util.List.of(array);
        }
        return java.util.List.of();
    }

    /** {@code @nombreDeBean} en una expresión SpEL; no confunde {@code #param} ni literales. */
    private static final java.util.regex.Pattern REFERENCIA_A_BEAN =
            java.util.regex.Pattern.compile("(^|[^\\w'])@[A-Za-z_]");

    // ------------------------------------------------- Interfaces de servicio (reglas 3, 7)

    @ArchTest
    static final ArchRule los_controllers_dependen_de_interfaces = noClasses()
            .that().resideInAPackage(ROOT + ".controller..")
            .should().dependOnClassesThat().areAnnotatedWith(Service.class)
            .because("el controller depende siempre de IXService, nunca de XService");

    @ArchTest
    static final ArchRule los_servicios_implementan_su_interface = classes()
            .that().areAnnotatedWith(Service.class)
            .should().resideInAPackage(ROOT + ".service..")
            .andShould().haveSimpleNameEndingWith("Service")
            .andShould().implement(JavaClass.Predicates.simpleNameStartingWith("I")
                    .and(JavaClass.Predicates.simpleNameEndingWith("Service")))
            .because("todo @Service con lógica de negocio expone una interface IXService");

    @ArchTest
    static final ArchRule los_controllers_viven_en_controller = classes()
            .that().areAnnotatedWith(RestController.class)
            .should().resideInAPackage(ROOT + ".controller..")
            .andShould().haveSimpleNameEndingWith("Controller");

    // ------------------------------------------- Persistencia no cruza hacia arriba (regla 4)

    @ArchTest
    static final ArchRule las_entidades_viven_en_repository_entity = classes()
            .that().areAnnotatedWith("jakarta.persistence.Entity")
            .should().resideInAPackage(ROOT + ".repository.entity..")
            .because("regla 5: las anotaciones de JPA viven en repository/entity");

    @ArchTest
    static final ArchRule los_repositorios_devuelven_tipos_con_nombre = methods()
            .that().areDeclaredInClassesThat(
                    assignableTo(org.springframework.data.repository.Repository.class)
                            .or(annotatedWith(org.springframework.stereotype.Repository.class)))
            .and().arePublic()
            .should(new ArchCondition<JavaMethod>("no devolver Object[], Map ni Tuple") {
                @Override
                public void check(JavaMethod method, ConditionEvents events) {
                    if (esTipoSinNombre(method.getReturnType())) {
                        events.add(SimpleConditionEvent.violated(method, method.getFullName()
                                + " devuelve " + method.getReturnType().getName()));
                    }
                }
            })
            .because("regla 4: declarar una proyección con nombres; el casting se queda en repository");

    // ------------------------------------------------------- model sin framework (regla 5)

    @ArchTest
    static final ArchRule model_compila_sin_spring_ni_jpa = noClasses()
            .that().resideInAPackage(ROOT + ".model..")
            .should().dependOnClassesThat().resideInAnyPackage(
                    "org.springframework..", "jakarta.persistence..", "org.hibernate..")
            .because("regla 5: model compila sin Spring");

    @ArchTest
    static final ArchRule las_respuestas_son_records = classes()
            .that().resideInAPackage(ROOT + ".model..")
            .and().haveSimpleNameEndingWith("Response")
            .should(new ArchCondition<JavaClass>("ser un record") {
                @Override
                public void check(JavaClass clazz, ConditionEvents events) {
                    boolean esRecord = clazz.getRawSuperclass()
                            .map(s -> s.getName().equals("java.lang.Record"))
                            .orElse(false);
                    if (!esRecord) {
                        events.add(SimpleConditionEvent.violated(clazz, clazz.getName() + " no es un record"));
                    }
                }
            })
            .because("los DTO de respuesta son record: inmutables una vez construidos");

    // ---------------------------------------------------- Errores y transacciones

    @ArchTest
    static final ArchRule exception_handlers_solo_en_el_advice = methods()
            .that().areAnnotatedWith(ExceptionHandler.class)
            .should().beDeclaredInClassesThat().areMetaAnnotatedWith(ControllerAdvice.class)
            .because("un único @ControllerAdvice global; no dispersar @ExceptionHandler");

    @ArchTest
    static final ArchRule servicios_sin_excepciones_genericas = noClasses()
            .that().resideInAPackage(ROOT + ".service..")
            .should(THROW_GENERIC_EXCEPTIONS)
            .because("lanzar la excepción de dominio más específica (jerarquía AppException)");

    @ArchTest
    static final ArchRule transactional_solo_en_service = noMethods()
            .that().areDeclaredInClassesThat().resideOutsideOfPackage(ROOT + ".service..")
            .should().beAnnotatedWith("org.springframework.transaction.annotation.Transactional")
            .because("las transacciones se declaran en la capa de service, no en controller");

    // ---------------------------------------------------- Higiene general

    @ArchTest
    static final ArchRule sin_inyeccion_por_campo = freeze(NO_CLASSES_SHOULD_USE_FIELD_INJECTION);

    @ArchTest
    static final ArchRule sin_java_util_logging = NO_CLASSES_SHOULD_USE_JAVA_UTIL_LOGGING;

    @ArchTest
    static final ArchRule sin_system_out = NO_CLASSES_SHOULD_ACCESS_STANDARD_STREAMS;

    // ---------------------------------------------------- Auxiliares

    private static final DescribedPredicate<JavaClass> SIN_NOMBRE = DescribedPredicate.describe(
            "Object[], Map o Tuple",
            c -> (c.isArray() && c.getComponentType().getName().equals("java.lang.Object"))
                    || c.isAssignableTo(Map.class)
                    || c.getName().equals("jakarta.persistence.Tuple"));

    /** Detecta el tipo prohibido también dentro de genéricos: {@code List<Object[]>}. */
    private static boolean esTipoSinNombre(JavaType type) {
        if (SIN_NOMBRE.test(type.toErasure())) {
            return true;
        }
        if (type instanceof JavaParameterizedType parameterized) {
            return parameterized.getActualTypeArguments().stream()
                    .anyMatch(ArchitectureTest::esTipoSinNombre);
        }
        return false;
    }
}
