package com.ekride.auth;

import com.ekride.config.AuthProperties;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.util.Collections;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * Validates that a Sign Up email belongs to an allowed Dhaka university domain
 * (exact match or valid subdomain match).
 */
@Component
public class UniversityEmailValidator {

    private static final Logger log = LoggerFactory.getLogger(UniversityEmailValidator.class);

    private static final String BUILT_IN_DOMAINS_RESOURCE = "/dhaka-university-domains.txt";
    private static final Pattern VALID_SUBDOMAIN_LABEL = Pattern.compile("^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$");
    public static final String INVALID_DHAKA_UNIVERSITY_EMAIL_MESSAGE =
            "Please use an official Dhaka university email address "
            + "(e.g., @du.ac.bd, @buet.ac.bd, @northsouth.edu, @g.bracu.ac.bd)";

    private static final Set<String> FALLBACK_BUILT_IN_DOMAINS = Set.of(
            "adust.edu.bd", "aiub.edu", "akmu.edu.bd", "asaub.edu.bd", "aub.ac.bd", "aust.edu",
            "biu.ac.bd", "bracu.ac.bd", "bsmmu.ac.bd", "bsmrmu.edu.bd", "bu.edu.bd", "bubt.edu.bd",
            "buet.ac.bd", "buft.edu.bd", "buhs.ac.bd", "bup.edu.bd", "butex.edu.bd",
            "cityuniversity.edu.bd", "cub.edu.bd", "cust.edu.bd", "cwu.edu.bd",
            "daffodilvarsity.edu.bd", "diu.ac", "diu.edu.bd", "du.ac.bd", "easternuni.edu.bd",
            "eub.edu.bd", "ewubd.edu", "fiu.edu.bd", "gonouniversity.edu.bd", "green.edu.bd",
            "iau.edu.bd", "isu.ac.bd", "iub.edu.bd", "iubat.edu", "ius.edu.bd", "jnu.ac.bd",
            "juniv.edu", "manarat.ac.bd", "mist.ac.bd", "ndub.edu.bd", "northsouth.edu",
            "nub.ac.bd", "primeasia.edu.bd", "primeuniversity.edu.bd", "pu.edu.bd", "pub.ac.bd",
            "royal.edu.bd", "sau.edu.bd", "seu.edu.bd", "smuct.ac.bd", "southasiauni.ac.bd",
            "stamforduniversity.edu.bd", "su.edu.bd", "sub.edu.bd",
            "themillenniumuniversity.edu.bd", "uap-bd.edu", "uits.edu.bd", "uiu.ac.bd",
            "ulab.edu.bd", "uoda.edu.bd", "uttarauniversity.edu.bd", "vub.edu.bd", "wub.edu.bd",
            "zums.edu.bd",
            "aub.edu.bd", "bmu.ac.bd", "bsmmu.edu.bd", "cityuniversity.ac.bd", "cust.ac.bd",
            "dcu.ac.bd", "grameenu.ac", "iiustb.edu.bd", "iub.ac.bd", "presidency.edu.bd",
            "primeuniversity.ac.bd", "stamford.university", "tuca.edu.bd", "uits.ac.bd",
            "uttara.ac.bd"
    );

    private final AuthProperties authProperties;
    private final Set<String> builtInDomains;

    public UniversityEmailValidator(AuthProperties authProperties) {
        this.authProperties = authProperties;
        this.builtInDomains = loadBuiltInDomains();
    }

    public Set<String> getEffectiveAllowedDomains() {
        Set<String> merged = new LinkedHashSet<>();
        if (authProperties.isIncludeBuiltInDhakaDomains()) {
            merged.addAll(builtInDomains);
        }
        List<String> extra = authProperties.getAllowedEmailDomains();
        if (extra != null) {
            for (String domain : extra) {
                String normalized = normalizeDomain(domain);
                if (!normalized.isEmpty()) {
                    merged.add(normalized);
                }
            }
        }
        return Collections.unmodifiableSet(merged);
    }

    public void validateForSignUp(String email) {
        if (!isAllowedUniversityEmail(email)) {
            throw new IllegalArgumentException(INVALID_DHAKA_UNIVERSITY_EMAIL_MESSAGE);
        }
    }

    public boolean isAllowedUniversityEmail(String email) {
        if (email == null) {
            return false;
        }
        String normalized = email.trim().toLowerCase(Locale.ROOT);
        if (normalized.isEmpty() || normalized.contains(" ")) {
            return false;
        }

        String[] parts = normalized.split("@", -1);
        if (parts.length != 2 || parts[0].isEmpty() || parts[1].isEmpty()) {
            return false;
        }

        String domain = parts[1];
        Set<String> allowedDomains = getEffectiveAllowedDomains();
        if (allowedDomains.isEmpty()) {
            return false;
        }

        for (String base : allowedDomains) {
            if (domain.equals(base)) {
                return true;
            }
            String suffix = "." + base;
            if (domain.endsWith(suffix)) {
                String subdomainPart = domain.substring(0, domain.length() - suffix.length());
                if (hasValidSubdomainLabels(subdomainPart)) {
                    return true;
                }
            }
        }
        return false;
    }

    private Set<String> loadBuiltInDomains() {
        Set<String> loaded = new LinkedHashSet<>();
        try (InputStream is = UniversityEmailValidator.class.getResourceAsStream(BUILT_IN_DOMAINS_RESOURCE)) {
            if (is != null) {
                try (BufferedReader reader = new BufferedReader(new InputStreamReader(is, StandardCharsets.UTF_8))) {
                    String line;
                    while ((line = reader.readLine()) != null) {
                        String trimmed = line.trim();
                        if (trimmed.isEmpty() || trimmed.startsWith("#")) {
                            continue;
                        }
                        String normalized = normalizeDomain(trimmed);
                        if (!normalized.isEmpty()) {
                            loaded.add(normalized);
                        }
                    }
                }
            }
        } catch (IOException ex) {
            log.warn("Failed to read {}: {}. Using fallback domain list.", BUILT_IN_DOMAINS_RESOURCE, ex.getMessage());
        }
        if (loaded.isEmpty()) {
            return FALLBACK_BUILT_IN_DOMAINS;
        }
        return Collections.unmodifiableSet(loaded);
    }

    private String normalizeDomain(String raw) {
        if (raw == null) {
            return "";
        }
        String trimmed = raw.trim().toLowerCase(Locale.ROOT);
        while (trimmed.startsWith(".")) {
            trimmed = trimmed.substring(1);
        }
        return trimmed;
    }

    private boolean hasValidSubdomainLabels(String subdomainPart) {
        if (subdomainPart.isEmpty()) {
            return false;
        }
        String[] labels = subdomainPart.split("\\.", -1);
        for (String label : labels) {
            if (!VALID_SUBDOMAIN_LABEL.matcher(label).matches()) {
                return false;
            }
        }
        return true;
    }
}
