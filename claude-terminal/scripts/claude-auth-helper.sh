#!/bin/bash

# Claude Authentication Helper
# Tips for pasting the sign-in code, then the standard sign-in.
#
# A sign-in code is only valid in the claude process that printed its URL
# (PKCE), so it has to be pasted into that process's prompt. Earlier, this
# menu also offered "Manual input" and "Read from /config/auth-code.txt",
# which piped the code into a new claude: piped stdin becomes the first chat
# prompt there, so neither ever signed anyone in.

show_auth_menu() {
    clear
    echo "╔════════════════════════════════════════╗"
    echo "║       🔐  Claude Auth Helper           ║"
    echo "╚════════════════════════════════════════╝"
    echo ""
    echo "  Trouble pasting the auth code?"
    echo ""
    echo "   1) 🔄  Retry standard auth"
    echo "   2) ❌  Exit"
    echo ""
}

retry_standard_auth() {
    echo ""
    echo "🔄 Starting standard Claude authentication..."
    echo ""
    echo "Tips for pasting in the web terminal:"
    echo "• Try Ctrl+Shift+V"
    echo "• Try right-clicking"
    echo "• Try the browser's Edit menu > Paste"
    echo "• On mobile, long-press may show paste option"
    echo ""
    sleep 2
    exec claude
}

main() {
    while true; do
        show_auth_menu

        echo -n "Enter your choice [1-2]: "
        read -r choice

        case "$choice" in
            1)
                retry_standard_auth
                ;;
            2)
                echo "👋 Exiting..."
                exit 0
                ;;
            *)
                echo "❌ Invalid choice"
                sleep 1
                ;;
        esac
    done
}

# Run main only when executed, so tests can source this file
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    main "$@"
fi
