<?php
/**
 * Plain PHP checks, no WordPress needed: php tests/loader.php
 * Each case loads a plugin.php for one address and looks at which plugins stay active.
 */
if ( PHP_SAPI !== 'cli' ) {
	exit;
}

define( 'ABSPATH', __DIR__ . '/' );

$filters = array();
function add_filter( $hook, $callback ) {
	$GLOBALS['filters'][] = array( $hook, $callback );
}

require __DIR__ . '/../src/SelectivePluginLoader.php';

$plugins = array(
	'ajax-search-pro/ajax-search-pro.php',
	'elementor/elementor.php',
	'elementor-pro/elementor-pro.php',
	'generateblocks/plugin.php',
	'the-events-calendar/the-events-calendar.php',
	'woocommerce/woocommerce.php',
	'wordpress-seo/wp-seo.php',
);

/** The short names of the plugins that stay active on $uri. */
function active( $uri, $load, $post = array() ) {
	$GLOBALS['filters']     = array();
	$_SERVER['REQUEST_URI'] = $uri;
	$_POST                  = $post;
	$load();
	$plugins = $GLOBALS['plugins'];
	foreach ( $GLOBALS['filters'] as list( $hook, $callback ) ) {
		if ( 'option_active_plugins' === $hook ) {
			$plugins = $callback( $plugins );
		}
	}
	return implode( ' ', array_map( 'dirname', $plugins ) );
}

// The site file is staged beside src/ on deploy; here its require is already met by the class above.
$site_code = str_replace(
	"require_once __DIR__ . '/src/SelectivePluginLoader.php';",
	'',
	file_get_contents( __DIR__ . '/../sites/ajaxsearchpro.com/plugin.php' ),
	$replaced
);
$site = function () use ( $site_code ) {
	eval( '?>' . $site_code );
};
$regex = function ( $pattern ) {
	return function () use ( $pattern ) {
		new WPDreams\WPMU\SelectivePluginLoader( array( 'woo' => 'woocommerce/woocommerce.php' ), array( 'woo' => array( $pattern ) ) );
	};
};

$all    = 'ajax-search-pro elementor elementor-pro generateblocks the-events-calendar woocommerce wordpress-seo';
$no_woo = 'ajax-search-pro elementor elementor-pro generateblocks the-events-calendar wordpress-seo';
$base   = 'ajax-search-pro wordpress-seo';

$cases = array(
	array( 'the site file loads the class once', 1, $replaced ),
	array( 'front page', $base, active( '/', $site ) ),
	array( 'a normal page', $base, active( '/pricing/?utm_source=x', $site ) ),
	array( 'the shop', 'ajax-search-pro woocommerce wordpress-seo', active( '/shop/', $site ) ),
	array( 'the events page', 'ajax-search-pro the-events-calendar wordpress-seo', active( '/events-search-and-filter/', $site ) ),
	array( 'an Elementor page', 'ajax-search-pro elementor elementor-pro woocommerce wordpress-seo', active( '/elementor-live-filter/', $site ) ),
	array( 'the Elementor product page', 'ajax-search-pro elementor elementor-pro woocommerce wordpress-seo', active( '/elementor-live-product-filter/', $site ) ),
	array( 'the Elementor results page', 'ajax-search-pro elementor elementor-pro woocommerce wordpress-seo', active( '/elementor-results-page/?s=x', $site ) ),
	array( 'the JetEngine page, a video only', 'ajax-search-pro elementor woocommerce wordpress-seo', active( '/jet-engine-listing-grid-filter/', $site ) ),
	array( 'the dashboard', $all, active( '/wp-admin/plugins.php', $site ) ),
	array( 'no address (command line)', $base, active( '', $site ) ),

	// The part after the question mark counts too.
	array( 'the WooCommerce cart call', 'ajax-search-pro woocommerce wordpress-seo', active( '/?wc-ajax=get_refreshed_fragments', $site ) ),
	array( 'the Elementor preview', 'ajax-search-pro elementor elementor-pro woocommerce wordpress-seo', active( '/pricing/?elementor-preview=12', $site ) ),

	// A live search.
	array( 'a search on a normal page', 'ajax-search-pro', active( '/wp-admin/admin-ajax.php', $site, array( 'asid' => '1' ) ) ),
	array( 'a WooCommerce search', 'ajax-search-pro woocommerce', active( '/wp-admin/admin-ajax.php', $site, array( 'asid' => '8' ) ) ),

	// Regex patterns keep matching the path alone: an anchor still works with a query behind it.
	array( 'regex, front page', $all, active( '/', $regex( '^/?$' ) ) ),
	array( 'regex, front page with a query', $all, active( '/?utm_source=x', $regex( '^/?$' ) ) ),
	array( 'regex, another page', $no_woo, active( '/blog/', $regex( '^/?$' ) ) ),
	array( 'regex, the query is not the path', $no_woo, active( '/?x=/blog/a', $regex( '^/blog/[^/]+$' ) ) ),
);

$failed = 0;
foreach ( $cases as list( $name, $want, $got ) ) {
	$ok      = $want === $got;
	$failed += $ok ? 0 : 1;
	echo $ok ? 'ok    ' : 'FAIL  ', $name, $ok ? '' : "\n        want: $want\n        got:  $got", "\n";
}
echo count( $cases ) - $failed, ' of ', count( $cases ), " passed\n";
exit( $failed ? 1 : 0 );
