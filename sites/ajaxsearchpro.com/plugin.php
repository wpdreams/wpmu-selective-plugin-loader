<?php
namespace WPDreams\WPMU;

if ( ! defined( 'ABSPATH' ) ) {
	exit;
}

require_once __DIR__ . '/src/SelectivePluginLoader.php';

// The plugin map of ajaxsearchpro.com. The deploy workflow installs this file there as plugin.php.
new SelectivePluginLoader(
	array(
		'events' => 'the-events-calendar/the-events-calendar.php',
		'woocommerce' => 'woocommerce/woocommerce.php',
		'elementor' => 'elementor/elementor.php',
		'elementor-pro' => 'elementor-pro/elementor-pro.php',
		'generateblocks' => 'generateblocks/plugin.php',
	),
	array(
		'events' => array('/events-search-and-filter/'),
		'woocommerce' => array('/woocommerce-search/', '/shop/', '/shop-search/', '/elementor-live-product-filter/', '/product/', 'elementor', 'jet-engine', 'jetpack', 'wp-admin', 'wp-json', 'wc-ajax', 'cart'),
		'elementor' => array('wp-json/elementor/', '/elementor-live-filter/', '/elementor-live-product-filter/', '/elementor-results-page/', 'jet-engine', 'elementor' ),
		'elementor-pro' => array('wp-json/elementor/', '/elementor-live-filter/', '/elementor-live-product-filter/', '/elementor-results-page/', 'elementor'),
		'generateblocks' => array('generateblocks', 'wp-admin', 'wp-json'),
	)
);

// Ajax Search Cases
add_filter( 'option_active_plugins', function($plugins){
	if ( !isset($_POST['asid']) ) {
		return $plugins;
	}

	$disable_ajax = array(
		'wordpress-seo/wp-seo.php',
		'elementor/elementor.php',
		'elementor-pro/elementor-pro.php',
		'generateblocks/plugin.php',
		'the-events-calendar/the-events-calendar.php'
	);
	foreach ( $disable_ajax as $handle ) {
		$k = array_search( $handle, $plugins );
		if( false !== $k ){
			unset( $plugins[$k] );
		}
	}

	// Woocommerce needed for the add-to cart and other advanced fields for the woo searches
	if ( !in_array(intval($_POST['asid']), array(8, 9)) ) {
		$k = array_search( 'woocommerce/woocommerce.php', $plugins );
		if( false !== $k ){
			unset( $plugins[$k] );
		}
	}

	return $plugins;
});
