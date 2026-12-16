<?php /** @noinspection PhpUndefinedFunctionInspection */

namespace WPDreams\WPMU;

if ( ! defined( 'ABSPATH' ) ) {
	exit;
}

class SelectivePluginLoader {
	private
		$disable_plugins,
		$allow_on_pages,
		$request_uri,
		$request_path;

	function __construct( $disable_plugins, $allow_on_pages ) {
		$this->disable_plugins = $disable_plugins;
		$this->allow_on_pages = $allow_on_pages;
		$this->request_uri = $_SERVER['REQUEST_URI'];
		$this->request_path = (string) parse_url( $this->request_uri, PHP_URL_PATH );
		if ( strpos( $this->request_path, '/wp-admin/' ) === false ) {
			add_filter( 'option_active_plugins', array($this, 'handle'));
		}
	}

	/**
	 * Handles the plugin exclusion
	 *
	 * A page entry is a regex on the path, so anchors ignore the query string, or plain text anywhere in the address:
	 * WooCommerce's cart calls (/?wc-ajax=...) and the Elementor preview (?elementor-preview=...) are known by their query.
	 *
	 * @param $plugins array Plugins list
	 * @return array
	 */
	function handle( $plugins ) {
		foreach ( $this->allow_on_pages as $pkey => $pages ) {
			foreach ( $pages as $page ) {
				if ( preg_match( '#' . $page . '#', $this->request_path )
                                  || strpos( $this->request_uri, $page ) !== false ) {
					unset($this->disable_plugins[$pkey]);
				}
			}
		}

		foreach ( $this->disable_plugins as $plugin ) {
			$k = array_search( $plugin, $plugins );
			if( false !== $k ){
				unset( $plugins[$k] );
			}
		}
		return $plugins;
	}
}
