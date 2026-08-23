package org.software.code.gateway;

import org.junit.Test;
import org.springframework.cloud.gateway.route.RouteDefinition;
import org.springframework.cloud.gateway.config.GatewayProperties;
import org.springframework.boot.context.properties.bind.Bindable;
import org.springframework.boot.context.properties.bind.Binder;
import org.springframework.boot.env.YamlPropertySourceLoader;
import org.springframework.core.env.MutablePropertySources;
import org.springframework.core.env.PropertySource;
import org.springframework.core.io.ClassPathResource;
import java.io.IOException;
import java.util.List;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

public class PaymentV2RouteTest {
    @Test
    public void paymentRoutePreservesThePublicV2PathForThePaymentService() throws IOException {
        GatewayProperties gateway = loadGatewayProperties();
        RouteDefinition payment = gateway.getRoutes().stream()
                .filter(route -> "appPayment".equals(route.getId()))
                .findFirst()
                .orElseThrow(() -> new AssertionError("payment route is missing"));

        assertEquals("lb://appPayment", payment.getUri().toString());
        assertTrue("payment route must not strip the /payment prefix", payment.getFilters().stream()
                .noneMatch(filter -> "StripPrefix".equals(filter.getName())));
        assertTrue(payment.getPredicates().stream().anyMatch(predicate ->
                "Path".equals(predicate.getName()) && predicate.getArgs().containsValue("/payment/**")));
    }

    private GatewayProperties loadGatewayProperties() throws IOException {
        List<PropertySource<?>> loaded = new YamlPropertySourceLoader()
                .load("gateway", new ClassPathResource("bootstrap.yml.template"));
        MutablePropertySources sources = new MutablePropertySources();
        loaded.forEach(sources::addLast);
        return new Binder(org.springframework.boot.context.properties.source.ConfigurationPropertySources.from(sources))
                .bind("spring.cloud.gateway", Bindable.of(GatewayProperties.class))
                .orElseThrow(() -> new AssertionError("gateway configuration is missing"));
    }

}
