/// Maps canonical topic keys (from `topics_and_subtopics.json`) to bundled
/// monochrome transparent PNG icon assets.
///
/// Icons are pure black (`#000000`) with smooth anti-aliased alpha so they can
/// be tinted dynamically with any subject accent or theme color via
/// `Image.asset(..., color: tint, colorBlendMode: BlendMode.srcIn)`.
abstract final class TopicIconAssets {
  TopicIconAssets._();

  static const String _ancientHistoryDir =
      'assets/images/topics/ancient_history';
  static const String _medievalHistoryDir =
      'assets/images/topics/medieval_history';
  static const String _modernHistoryDir = 'assets/images/topics/modern_history';
  static const String _artAndCultureDir =
      'assets/images/topics/art_and_culture';
  static const String _geographyDir = 'assets/images/topics/geography';
  static const String _environmentDir = 'assets/images/topics/environment';
  static const String _polityDir = 'assets/images/topics/polity';
  static const String _economyDir = 'assets/images/topics/economy';

  static const Map<String, String> _byTopicKey = <String, String>{
    // Ancient History (14)
    'Ancient Art and Architecture':
        '$_ancientHistoryDir/ancient_art_and_architecture.png',
    'Ancient Economy and Trade':
        '$_ancientHistoryDir/ancient_economy_and_trade.png',
    'Ancient South India': '$_ancientHistoryDir/ancient_south_india.png',
    'Education and Learning Centres':
        '$_ancientHistoryDir/education_and_learning_centres.png',
    'Gupta Empire': '$_ancientHistoryDir/gupta_empire.png',
    'Indus Valley Civilisation':
        '$_ancientHistoryDir/indus_valley_civilisation.png',
    'Jainism and Buddhism': '$_ancientHistoryDir/jainism_and_buddhism.png',
    'Mahajanapadas and Rise of Magadha':
        '$_ancientHistoryDir/mahajanapadas_and_rise_of_magadha.png',
    'Mauryan Empire': '$_ancientHistoryDir/mauryan_empire.png',
    'Post-Gupta Period': '$_ancientHistoryDir/post_gupta_period.png',
    'Post-Mauryan Period': '$_ancientHistoryDir/post_mauryan_period.png',
    'Prehistory and Protohistory':
        '$_ancientHistoryDir/prehistory_and_protohistory.png',
    'Varna, Caste and Society':
        '$_ancientHistoryDir/varna_caste_and_society.png',
    'Vedic Age': '$_ancientHistoryDir/vedic_age.png',

    // Medieval History (13)
    'Bahmani and Deccan Sultanates':
        '$_medievalHistoryDir/bahmani_and_deccan_sultanates.png',
    'Delhi Sultanate — Foundation':
        '$_medievalHistoryDir/delhi_sultanate_foundation.png',
    'Delhi Sultanate — Khilji and Tughlaq':
        '$_medievalHistoryDir/delhi_sultanate_khilji_and_tughlaq.png',
    'Delhi Sultanate — Later Period':
        '$_medievalHistoryDir/delhi_sultanate_later_period.png',
    'Early Medieval Period': '$_medievalHistoryDir/early_medieval_period.png',
    'Maratha Empire': '$_medievalHistoryDir/maratha_empire.png',
    'Medieval Art and Architecture':
        '$_medievalHistoryDir/medieval_art_and_architecture.png',
    'Medieval Bhakti and Sufi Movements':
        '$_medievalHistoryDir/medieval_bhakti_and_sufi_movements.png',
    'Mughal Administration and Economy':
        '$_medievalHistoryDir/mughal_administration_and_economy.png',
    'Mughal Empire — Foundation and Expansion':
        '$_medievalHistoryDir/mughal_empire_foundation_and_expansion.png',
    'Regional Kingdoms — North and East':
        '$_medievalHistoryDir/regional_kingdoms_north_and_east.png',
    'Sher Shah Suri': '$_medievalHistoryDir/sher_shah_suri.png',
    'Vijayanagara Empire': '$_medievalHistoryDir/vijayanagara_empire.png',

    // Modern History (15)
    'British Expansion': '$_modernHistoryDir/british_expansion.png',
    'Constitutional Developments':
        '$_modernHistoryDir/constitutional_developments.png',
    'Early Nationalist Movement':
        '$_modernHistoryDir/early_nationalist_movement.png',
    'Economic Impact of British Rule':
        '$_modernHistoryDir/economic_impact_of_british_rule.png',
    'European Advent in India':
        '$_modernHistoryDir/european_advent_in_india.png',
    'Gandhian Era': '$_modernHistoryDir/gandhian_era.png',
    'Other Political Streams': '$_modernHistoryDir/other_political_streams.png',
    'Peasant and Tribal Movements':
        '$_modernHistoryDir/peasant_and_tribal_movements.png',
    'Post-1947 Integration': '$_modernHistoryDir/post_1947_integration.png',
    'Press, Education and Economic Critique':
        '$_modernHistoryDir/press_education_and_economic_critique.png',
    'Revolt of 1857': '$_modernHistoryDir/revolt_of_1857.png',
    'Revolutionary Nationalism':
        '$_modernHistoryDir/revolutionary_nationalism.png',
    'Social and Religious Reform Movements':
        '$_modernHistoryDir/social_and_religious_reform_movements.png',
    'Towards Independence': '$_modernHistoryDir/towards_independence.png',
    'Women in the Freedom Struggle':
        '$_modernHistoryDir/women_in_the_freedom_struggle.png',

    // Art and Culture (17)
    'Architecture — Ancient': '$_artAndCultureDir/architecture_ancient.png',
    'Architecture — Medieval and Modern':
        '$_artAndCultureDir/architecture_medieval_and_modern.png',
    'Buddhist Architecture': '$_artAndCultureDir/buddhist_architecture.png',
    'Classical Dance Forms': '$_artAndCultureDir/classical_dance_forms.png',
    'Classical Music Theory': '$_artAndCultureDir/classical_music_theory.png',
    'Crafts and Textiles': '$_artAndCultureDir/crafts_and_textiles.png',
    'Festivals and Rituals': '$_artAndCultureDir/festivals_and_rituals.png',
    'Folk and Tribal Arts': '$_artAndCultureDir/folk_and_tribal_arts.png',
    'Jain Temple Architecture':
        '$_artAndCultureDir/jain_temple_architecture.png',
    'Literature': '$_artAndCultureDir/literature.png',
    'Music': '$_artAndCultureDir/music.png',
    'Paintings': '$_artAndCultureDir/paintings.png',
    'Philosophical Schools': '$_artAndCultureDir/philosophical_schools.png',
    'Puppetry and Theatre': '$_artAndCultureDir/puppetry_and_theatre.png',
    'Sculpture': '$_artAndCultureDir/sculpture.png',
    'UNESCO Intangible Cultural Heritage':
        '$_artAndCultureDir/unesco_intangible_cultural_heritage.png',
    'UNESCO World Heritage Sites':
        '$_artAndCultureDir/unesco_world_heritage_sites.png',

    // Geography (14)
    'Agriculture in India': '$_geographyDir/agriculture_in_india.png',
    'Climate of India': '$_geographyDir/climate_of_india.png',
    'Climatology': '$_geographyDir/climatology.png',
    'Drainage System of India': '$_geographyDir/drainage_system_of_india.png',
    'Geomorphology': '$_geographyDir/geomorphology.png',
    'Industries of India': '$_geographyDir/industries_of_india.png',
    'Mapping and Static GK': '$_geographyDir/mapping_and_static_gk.png',
    'Minerals and Energy Resources':
        '$_geographyDir/minerals_and_energy_resources.png',
    'Natural Vegetation of India':
        '$_geographyDir/natural_vegetation_of_india.png',
    'Oceanography': '$_geographyDir/oceanography.png',
    'Physical Geography of India':
        '$_geographyDir/physical_geography_of_india.png',
    'Population and Urbanisation':
        '$_geographyDir/population_and_urbanisation.png',
    'Soils of India': '$_geographyDir/soils_of_india.png',
    'World Geography': '$_geographyDir/world_geography.png',

    // Environment (13)
    'Biodiversity': '$_environmentDir/biodiversity.png',
    'Biodiversity Legislation and Institutions':
        '$_environmentDir/biodiversity_legislation_and_institutions.png',
    'Climate Change': '$_environmentDir/climate_change.png',
    'Conservation': '$_environmentDir/conservation.png',
    'Ecology — Basic Concepts': '$_environmentDir/ecology_basic_concepts.png',
    'Ecosystem Types': '$_environmentDir/ecosystem_types.png',
    'Environmental Governance in India':
        '$_environmentDir/environmental_governance_in_india.png',
    'Environmental Legislation':
        '$_environmentDir/environmental_legislation.png',
    'Forest Types Classification':
        '$_environmentDir/forest_types_classification.png',
    'International Environmental Conventions':
        '$_environmentDir/international_environmental_conventions.png',
    'Natural Disasters': '$_environmentDir/natural_disasters.png',
    'Pollution': '$_environmentDir/pollution.png',
    'Sustainable Development': '$_environmentDir/sustainable_development.png',

    // Polity (17)
    'Amendment Procedure': '$_polityDir/amendment_procedure.png',
    'Citizenship': '$_polityDir/citizenship.png',
    'Constitutional and Statutory Bodies':
        '$_polityDir/constitutional_and_statutory_bodies.png',
    'Constitutional Foundations': '$_polityDir/constitutional_foundations.png',
    'Directive Principles of State Policy':
        '$_polityDir/directive_principles_of_state_policy.png',
    'Elections': '$_polityDir/elections.png',
    'Emergency Provisions': '$_polityDir/emergency_provisions.png',
    'Federal System': '$_polityDir/federal_system.png',
    'Fundamental Duties': '$_polityDir/fundamental_duties.png',
    'Fundamental Rights': '$_polityDir/fundamental_rights.png',
    'Judiciary': '$_polityDir/judiciary.png',
    'Local Government': '$_polityDir/local_government.png',
    'Parliament': '$_polityDir/parliament.png',
    'State Executive and Legislature':
        '$_polityDir/state_executive_and_legislature.png',
    'Statutory and Quasi-Judicial Bodies':
        '$_polityDir/statutory_and_quasi_judicial_bodies.png',
    'Union Executive — President': '$_polityDir/union_executive_president.png',
    'Union Executive — Vice President and PM':
        '$_polityDir/union_executive_vice_president_and_pm.png',

    // Economy (24)
    'Agriculture': '$_economyDir/agriculture.png',
    'Basic Economic Concepts': '$_economyDir/basic_economic_concepts.png',
    'Capital Markets and Financial Market':
        '$_economyDir/capital_markets_and_financial_market.png',
    'Capital Markets and Financial System':
        '$_economyDir/capital_markets_and_financial_system.png',
    'Climate and Sustainability Finance':
        '$_economyDir/climate_and_sustainability_finance.png',
    'Domestic Market Infrastructure':
        '$_economyDir/domestic_market_infrastructure.png',
    'Domestic Monetary and Banking':
        '$_economyDir/domestic_monetary_and_banking.png',
    'Domestic Planning and Development':
        '$_economyDir/domestic_planning_and_development.png',
    'Domestic Regulatory Bodies': '$_economyDir/domestic_regulatory_bodies.png',
    'External Sector': '$_economyDir/external_sector.png',
    'Fiscal Policy': '$_economyDir/fiscal_policy.png',
    'Global Development Banks': '$_economyDir/global_development_banks.png',
    'Global Economic Groupings': '$_economyDir/global_economic_groupings.png',
    'Global Monetary and Financial':
        '$_economyDir/global_monetary_and_financial.png',
    'Global Trade': '$_economyDir/global_trade.png',
    'Indices and Reports': '$_economyDir/indices_and_reports.png',
    'Inflation': '$_economyDir/inflation.png',
    'Infrastructure and Industry':
        '$_economyDir/infrastructure_and_industry.png',
    'Money and Banking': '$_economyDir/money_and_banking.png',
    'National Income Accounting': '$_economyDir/national_income_accounting.png',
    'Planning and Development': '$_economyDir/planning_and_development.png',
    'Poverty, Inequality and Employment':
        '$_economyDir/poverty_inequality_and_employment.png',
    'Statistical and Research Bodies':
        '$_economyDir/statistical_and_research_bodies.png',
    'Trade Policy': '$_economyDir/trade_policy.png',
  };

  /// Returns the bundled asset path for [topicKey], or `null` if no custom
  /// artwork is registered yet.
  static String? assetPathFor(String topicKey) {
    final direct = _byTopicKey[topicKey];
    if (direct != null) return direct;
    final normalized = topicKey.trim().toLowerCase();
    for (final entry in _byTopicKey.entries) {
      if (entry.key.toLowerCase() == normalized) return entry.value;
    }
    return null;
  }
}
