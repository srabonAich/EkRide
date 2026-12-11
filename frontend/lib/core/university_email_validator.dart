class UniversityEmailValidator {
  static const String invalidDhakaUniversityEmailMessage =
      'Please use an official Dhaka university email address '
      '(e.g., @du.ac.bd, @buet.ac.bd, @northsouth.edu, @g.bracu.ac.bd)';

  static const List<String> defaultDhakaUniversityDomains = [
    // 65 core Dhaka city university root domains
    'adust.edu.bd',
    'aiub.edu',
    'akmu.edu.bd',
    'asaub.edu.bd',
    'aub.ac.bd',
    'aust.edu',
    'biu.ac.bd',
    'bracu.ac.bd',
    'bsmmu.ac.bd',
    'bsmrmu.edu.bd',
    'bu.edu.bd',
    'bubt.edu.bd',
    'buet.ac.bd',
    'buft.edu.bd',
    'buhs.ac.bd',
    'bup.edu.bd',
    'butex.edu.bd',
    'cityuniversity.edu.bd',
    'cub.edu.bd',
    'cust.edu.bd',
    'cwu.edu.bd',
    'daffodilvarsity.edu.bd',
    'diu.ac',
    'diu.edu.bd',
    'du.ac.bd',
    'easternuni.edu.bd',
    'eub.edu.bd',
    'ewubd.edu',
    'fiu.edu.bd',
    'gonouniversity.edu.bd',
    'green.edu.bd',
    'iau.edu.bd',
    'isu.ac.bd',
    'iub.edu.bd',
    'iubat.edu',
    'ius.edu.bd',
    'jnu.ac.bd',
    'juniv.edu',
    'manarat.ac.bd',
    'mist.ac.bd',
    'ndub.edu.bd',
    'northsouth.edu',
    'nub.ac.bd',
    'primeasia.edu.bd',
    'primeuniversity.edu.bd',
    'pu.edu.bd',
    'pub.ac.bd',
    'royal.edu.bd',
    'sau.edu.bd',
    'seu.edu.bd',
    'smuct.ac.bd',
    'southasiauni.ac.bd',
    'stamforduniversity.edu.bd',
    'su.edu.bd',
    'sub.edu.bd',
    'themillenniumuniversity.edu.bd',
    'uap-bd.edu',
    'uits.edu.bd',
    'uiu.ac.bd',
    'ulab.edu.bd',
    'uoda.edu.bd',
    'uttarauniversity.edu.bd',
    'vub.edu.bd',
    'wub.edu.bd',
    'zums.edu.bd',
    // Additional clean root domains from dhaka_university_email_domains.csv
    'aub.edu.bd',
    'bmu.ac.bd',
    'bsmmu.edu.bd',
    'cityuniversity.ac.bd',
    'cust.ac.bd',
    'dcu.ac.bd',
    'grameenu.ac',
    'iiustb.edu.bd',
    'iub.ac.bd',
    'presidency.edu.bd',
    'primeuniversity.ac.bd',
    'stamford.university',
    'tuca.edu.bd',
    'uits.ac.bd',
    'uttara.ac.bd',
  ];

  static final RegExp _validSubdomainLabel =
      RegExp(r'^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$');

  static bool isAllowedUniversityEmail(
    String? email, {
    List<String> allowedDomains = defaultDhakaUniversityDomains,
  }) {
    if (email == null) return false;
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty || normalized.contains(' ')) {
      return false;
    }

    final parts = normalized.split('@');
    if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) {
      return false;
    }

    final domain = parts[1];
    for (final rawAllowed in allowedDomains) {
      var base = rawAllowed.trim().toLowerCase();
      while (base.startsWith('.')) {
        base = base.substring(1);
      }
      if (base.isEmpty) continue;

      if (domain == base) {
        return true;
      }

      final suffix = '.$base';
      if (domain.endsWith(suffix)) {
        final subdomainPart = domain.substring(0, domain.length - suffix.length);
        if (_hasValidSubdomainLabels(subdomainPart)) {
          return true;
        }
      }
    }
    return false;
  }

  static String? validateForSignUp(
    String? email, {
    List<String> allowedDomains = defaultDhakaUniversityDomains,
  }) {
    if (!isAllowedUniversityEmail(email, allowedDomains: allowedDomains)) {
      return invalidDhakaUniversityEmailMessage;
    }
    return null;
  }

  static bool _hasValidSubdomainLabels(String subdomainPart) {
    if (subdomainPart.isEmpty) return false;
    final labels = subdomainPart.split('.');
    for (final label in labels) {
      if (!_validSubdomainLabel.hasMatch(label)) {
        return false;
      }
    }
    return true;
  }
}
