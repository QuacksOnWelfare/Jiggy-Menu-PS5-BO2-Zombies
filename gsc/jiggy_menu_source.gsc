init()
{
    level.clientid = 0;
    precacheshader( "white" );
    level.airx_pq_players = [];
    level.airx_pq_perks = [];
    level.airx_pq_owners = [];
    level.airx_pq_rapid = [];
    level.airx_pq_worker = 0;
    level.airx_props = [];
    level.airx_zfreeze = 0;
    level.airx_lowgrav = 0;
    level.airx_superjump = 0;
    level.airx_slowmo = 0;
    level.airx_fastmo = 0;
    level.airx_lobbyspeed = 0;
    level.airx_str_count = 0;
    level.airx_str_seen = [];
    setdvar( "airx_cmd", "airxidle" );
    setdvar( "zombie_devgui", "airxidle" );
    airx_barrier_install();
    level thread onplayerconnect();
}

airx_barrier_install()
{
    if ( !isdefined( level.player_out_of_playable_area_monitor_callback ) )
    {
        level.airx_barrier_previous = undefined;
        level.player_out_of_playable_area_monitor_callback = ::airx_barrier_check;
    }
    else if ( level.player_out_of_playable_area_monitor_callback != ::airx_barrier_check )
    {
        level.airx_barrier_previous = level.player_out_of_playable_area_monitor_callback;
        level.player_out_of_playable_area_monitor_callback = ::airx_barrier_check;
    }
}

// Return 0 to skip the stock out-of-bounds kill for this player only.
airx_barrier_check()
{
    if ( isdefined( level.airx_barrier_previous ) )
    {
        if ( !self [[ level.airx_barrier_previous ]]() )
            return 0;
    }
    if ( isdefined( self.airx_barrier_disabled ) && self.airx_barrier_disabled )
        return 0;
    if ( isdefined( self.mod_ufo ) && self.mod_ufo )
        return 0;
    if ( isdefined( self.mod_jetpack ) && self.mod_jetpack )
        return 0;

    // Allow a player who turns flight off in the air to fall back down.
    if ( isdefined( self.airx_flight_base_z ) && isalive( self ) )
    {
        if ( self.origin[2] > self.airx_flight_base_z + 64 && !self isonground() )
        {
            if ( !isdefined( self.airx_flight_fall_start ) )
                self.airx_flight_fall_start = gettime();
            if ( gettime() - self.airx_flight_fall_start < 15000 )
                return 0;
        }
        self.airx_flight_base_z = undefined;
        self.airx_flight_fall_start = undefined;
    }
    return 1;
}

airx_barrier_flight_start()
{
    airx_barrier_install();
    if ( !isdefined( self.airx_flight_base_z ) )
        self.airx_flight_base_z = self.origin[2];
    self.airx_flight_fall_start = undefined;
}

toggle_death_barrier()
{
    airx_barrier_install();
    if ( isdefined( self.airx_barrier_disabled ) && self.airx_barrier_disabled )
        self.airx_barrier_disabled = 0;
    else
    {
        self.airx_barrier_disabled = 1;
    }
    self menu_message( "^6Disable Death Barrier" + onoff( self.airx_barrier_disabled ) );
}

onplayerconnect()
{
    for ( ;; )
    {
        level waittill( "connecting", player );
        player.clientid = level.clientid;
        level.clientid++;
        player thread onplayerspawned();
    }
}

onplayerspawned()
{
    self endon( "disconnect" );
    if ( !isdefined( self.menu_init ) )
    {
        self.menu_init = 0;
    }
    for ( ;; )
    {
        self waittill( "spawned_player" );
        if ( !isdefined( level.airx_height_base ) )
            level.airx_height_base = self.origin[2];
        airx_barrier_install();
        if ( !isdefined( level.overflow_anchor ) )
        {
            level.overflow_anchor = newhudelem();
            level.overflow_anchor.alpha = 0;
            level.overflow_anchor settext( "airx_anchor" );
        }
        if ( !self.menu_init )
        {
            self.menu_init = 1;
            if ( self menu_is_host() )
            {
                self.menu_access = 4;
            }
            else
            {
                self.menu_access = 0;
            }
            self thread menu_setup();
            if ( self menu_is_splitscreen() )
            {
                level thread menu_split_fallback();
            }
        }
    }
}

menu_is_splitscreen()
{
    if ( issplitscreen() )
    {
        return 1;
    }
    if ( self issplitscreen() )
    {
        return 1;
    }
    if ( isdefined( level.splitscreen ) && level.splitscreen )
    {
        return 1;
    }
    if ( getdvarint( "splitscreen_playerCount" ) > 1 )
    {
        return 1;
    }
    return 0;
}

menu_split_primary()
{
    if ( isdefined( level.players ) && level.players.size > 0 && isdefined( level.players[0] ) )
    {
        return level.players[0];
    }
    return undefined;
}

menu_is_host()
{
    if ( self menu_is_splitscreen() )
    {
        primary = self menu_split_primary();
        if ( isdefined( primary ) )
        {
            if ( self == primary )
            {
                return 1;
            }
            // Primary is known and this is not that player.
            // Still accept client 0 / entity 0 only when it is the same player,
            // otherwise a second local player must not become host.
            return 0;
        }
        if ( isdefined( self.clientid ) && self.clientid == 0 )
        {
            return 1;
        }
        if ( self getentitynumber() == 0 )
        {
            return 1;
        }
        return 0;
    }
    if ( self ishost() )
    {
        return 1;
    }
    if ( isdefined( level.players ) && level.players.size > 0 && self == level.players[0] )
    {
        return 1;
    }
    return 0;
}

menu_split_fallback()
{
    level notify( "airx_split_fallback" );
    level endon( "airx_split_fallback" );
    wait 1.5;
    if ( !isdefined( level.players ) || level.players.size < 1 )
    {
        return;
    }
    for ( i = 0; i < level.players.size; i++ )
    {
        p = level.players[i];
        if ( isdefined( p ) && isdefined( p.menu_access ) && p.menu_access >= 1 )
        {
            return;
        }
    }
    primary = level.players[0] menu_split_primary();
    if ( !isdefined( primary ) )
    {
        primary = level.players[0];
    }
    if ( !isdefined( primary ) )
    {
        return;
    }
    primary.menu_access = 4;
    if ( !isdefined( primary.menu_init ) || !primary.menu_init )
    {
        primary.menu_init = 1;
        primary thread menu_setup();
    }
    else
    {
        primary thread welcome_message();
        primary thread menu_remote_loop();
    }
}

menu_setup()
{
    self endon( "disconnect" );
    self.menu_open = 0;
    self.menu_closing = 0;
    self.menu_page = 0;
    self.menu_cur = 0;
    self.menu_count = 0;
    self.menu_target = 0;
    self.menu_theme = 0;
    self.menu_list_y = 74;
    // Calibrated against the 16:9 TV photo at the unchanged 1.22 list scale.
    self.menu_row_h = 14.25;
    self.menu_bar_h = 14;
    self.menu_bar_offset = 1.5;
    self.menu_w = 125;
    self.menu_x = 640 - self.menu_w - 50;
    self.menu_cursor = [];
    self.menu_melee_hold = 0;
    self.menu_last_sub = "";
    self.menu_last_list = "";

    self.mod_god = 0;
    self.mod_ammo = 0;
    self.mod_ufo = 0;
    self.mod_speed = 0;
    self.mod_invis = 0;
    self.mod_3rd = 0;
    self.mod_mjump = 0;
    self.mod_jetpack = 0;
    self.mod_phd = 0;
    self.mod_cherry = 0;
    self.mod_rapid = 0;
    self.mod_drop = 0;
    self.mod_blur = 0;
    self.mod_aim_ads = 0;
    self.mod_aim_unfair = 0;
    self.mod_aim_auto = 0;
    self.mod_bullet = 0;
    self.mod_fx = 0;
    self.mod_hud_hidden = 0;
    self.troll_spam = 0;
    self.troll_frozen = 0;
    self.troll_spin = 0;

    self thread menu_cleanup_on_death();
    self.menu_debug = 0;
    self thread menu_dpad_loop();
    self thread menu_debug_loop();
    if ( self.menu_access >= 1 )
    {
        self thread welcome_message();
    }
    if ( self menu_is_host() )
    {
        self thread menu_remote_loop();
    }

    for ( ;; )
    {
        if ( self.menu_access < 1 )
        {
            if ( self.menu_open )
            {
                self menu_close_ui();
            }
            wait 0.25;
            continue;
        }
        if ( !self.menu_open )
        {
            if ( self menu_r3_pressed() )
            {
                self.menu_melee_hold = 10;
            }
            else if ( self.menu_melee_hold > 0 )
            {
                self.menu_melee_hold--;
            }
            combo = self menu_l2_pressed() && ( self menu_r3_pressed() || self.menu_melee_hold > 0 );
            if ( combo )
            {
                self menu_open_ui();
                self.menu_melee_hold = 0;
                wait 0.30;
            }
        }
        else
        {
            dir = 0;
            if ( self.menu_ignore_l2 )
            {
                if ( !self menu_l2_pressed() )
                    self.menu_ignore_l2 = 0;
            }
            if ( self.menu_ignore_r2 )
            {
                if ( !self menu_r2_pressed() )
                    self.menu_ignore_r2 = 0;
            }
            if ( !self.menu_ignore_l2 && self menu_l2_pressed() )
                dir = -1;
            else if ( !self.menu_ignore_r2 && self menu_r2_pressed() )
                dir = 1;

            if ( dir != 0 )
            {
                if ( !isdefined( self.menu_scroll_dir ) || self.menu_scroll_dir != dir )
                {
                    self.menu_scroll_dir = dir;
                    self.menu_scroll_frames = 0;
                    self.menu_scroll_repeat = 0;
                    self menu_move( dir );
                }
                else
                {
                    self.menu_scroll_frames++;
                    if ( self.menu_scroll_frames == 5 )
                    {
                        self menu_move( dir );
                        self.menu_scroll_repeat = 0;
                    }
                    else if ( self.menu_scroll_frames > 5 )
                    {
                        self.menu_scroll_repeat++;
                        if ( self.menu_scroll_repeat >= 2 )
                        {
                            self menu_move( dir );
                            self.menu_scroll_repeat = 0;
                        }
                    }
                }
                self menu_block_selection();
            }
            else if ( self actionslotonebuttonpressed() || self actionslottwobuttonpressed() || self menu_raw_button( "DPAD_UP" ) || self menu_raw_button( "DPAD_DOWN" ) || ( isdefined( self.menu_dpad_time ) && self.menu_dpad_time == gettime() ) )
            {
                self.menu_scroll_dir = 0;
                self.menu_scroll_frames = 0;
                self menu_block_selection();
            }
            else
            {
                self.menu_scroll_dir = 0;
                self.menu_scroll_frames = 0;
                if ( !self jumpbuttonpressed() )
                    self.menu_scroll_block_x = 0;
                if ( !self stancebuttonpressed() )
                    self.menu_scroll_block_o = 0;
                if ( self jumpbuttonpressed() && ( !isdefined( self.menu_scroll_block_x ) || !self.menu_scroll_block_x ) )
                {
                    self menu_select();
                    wait 0.22;
                }
                else if ( self stancebuttonpressed() && ( !isdefined( self.menu_scroll_block_o ) || !self.menu_scroll_block_o ) )
                {
                    self menu_back();
                    wait 0.22;
                }
            }
        }
        wait 0.05;
    }
}

welcome_message()
{
    self endon( "disconnect" );
    if ( !isdefined( self.menu_access ) || self.menu_access < 1 )
        return;
    wait 1;
    if ( !isdefined( self.menu_access ) || self.menu_access < 1 )
        return;
    pname = "Airxzia";
    if ( isdefined( self.name ) && self.name != "" )
        pname = self.name;
    self.airx_welcome_text = "Welcome to Jiggy Menu v1.0, " + pname;

    scale = 1.35;
    if ( self.airx_welcome_text.size > 48 )
        scale = 1.15;

    el = self make_text( 0, 28, scale, ( 1, 0.30, 0.85 ), ( 0.12, 0.42, 1 ), 0.85, 0, 10, "", "objective" );
    sub = self make_text( 0, 54, 1.0, ( 1, 1, 1 ), ( 0.10, 0.18, 0.75 ), 0.35, 0, 10, "", "small" );
    if ( !isdefined( el ) || !isdefined( sub ) )
    {
        if ( isdefined( el ) ) el destroy();
        if ( isdefined( sub ) ) sub destroy();
        self iprintlnbold( self.airx_welcome_text );
        return;
    }
    halign = "center";
    valign = "top";
    if ( self menu_is_splitscreen() )
    {
        halign = "user_center";
        valign = "user_top";
    }
    el.horzalign = halign;
    el.vertalign = valign;
    el.alignx = "center";
    sub.horzalign = halign;
    sub.vertalign = valign;
    sub.alignx = "center";
    self.airx_welcome = el;
    self.airx_welcome_sub = sub;

    airx_settext( el, self.airx_welcome_text );
    airx_settext( sub, "Press L2 + R3 to open" );
    scroll = self make_text( 0, 68, 1.0, ( 1, 1, 1 ), ( 0, 0, 0 ), 0, 0, 10, "", "small" );
    self.airx_welcome_scroll = scroll;
    if ( isdefined( scroll ) )
    {
        scroll.horzalign = halign;
        scroll.vertalign = valign;
        scroll.alignx = "center";
        airx_settext( scroll, "D-Pad Up/Down to scroll - Hold L2 / R2 to auto-scroll" );
    }
    el.color = ( 1, 0.30, 0.85 );
    sub.color = ( 1, 1, 1 );

    wait 0.05;
    el fadeovertime( 0.6 );
    el.alpha = 1;
    el moveovertime( 0.6 );
    el.y = 42;
    sub fadeovertime( 0.6 );
    sub.alpha = 1;
    sub moveovertime( 0.6 );
    sub.y = 64;
    if ( isdefined( scroll ) )
    {
        scroll fadeovertime( 0.6 );
        scroll.alpha = 1;
        scroll moveovertime( 0.6 );
        scroll.y = 78;
    }

    wait 8.5;
    if ( isdefined( el ) )
    {
        el fadeovertime( 1.0 );
        el.alpha = 0;
        el moveovertime( 1.0 );
        el.y = 32;
    }
    if ( isdefined( sub ) )
    {
        sub fadeovertime( 1.0 );
        sub.alpha = 0;
        sub moveovertime( 1.0 );
        sub.y = 54;
    }
    if ( isdefined( scroll ) )
    {
        scroll fadeovertime( 1.0 );
        scroll.alpha = 0;
        scroll moveovertime( 1.0 );
        scroll.y = 68;
    }
    wait 1.1;
    if ( isdefined( el ) ) el destroy();
    if ( isdefined( sub ) ) sub destroy();
    if ( isdefined( scroll ) ) scroll destroy();
    self.airx_welcome = undefined;
    self.airx_welcome_sub = undefined;
    self.airx_welcome_scroll = undefined;
}

menu_cleanup_on_death()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        self waittill( "death" );
        self.airx_original_model = undefined;
        self.airx_flight_base_z = undefined;
        self.airx_flight_fall_start = undefined;
        if ( self.menu_open )
        {
            self menu_close_ui();
        }
        if ( self.mod_ufo )
        {
            self toggle_ufo();
        }
    }
}

airx_settext( el, txt )
{
    if ( !isdefined( el ) )
    {
        return;
    }
    if ( isdefined( el.airx_text ) && el.airx_text == txt )
        return;
    if ( !isdefined( level.airx_str_seen[txt] ) )
    {
        level.airx_str_seen[txt] = 1;
        level.airx_str_count++;
    }
    if ( level.airx_str_count >= 50 )
    {
        airx_overflow_clear();
        if ( !isdefined( level.airx_str_seen[txt] ) )
        {
            level.airx_str_seen[txt] = 1;
            level.airx_str_count++;
        }
    }
    el settext( txt );
    el.airx_text = txt;
}

airx_track( txt )
{
    if ( !isdefined( level.airx_str_seen[txt] ) )
    {
        level.airx_str_seen[txt] = 1;
        level.airx_str_count++;
    }
}

airx_restore_text( el, txt )
{
    if ( isdefined( el ) && isdefined( txt ) )
    {
        el settext( txt );
        airx_track( txt );
    }
}

airx_overflow_clear()
{
    level.airx_str_count = 0;
    level.airx_str_seen = [];
    if ( isdefined( level.overflow_anchor ) )
        level.overflow_anchor clearalltextafterhudelem();
    if ( isdefined( level.players ) )
    {
        for ( i = 0; i < level.players.size; i++ )
        {
            p = level.players[i];
            if ( !isdefined( p ) ) continue;
            if ( isdefined( p.menu_open ) && p.menu_open )
            {
                airx_restore_text( p.hud_title, "Jiggy Menu v1.0" );
                airx_restore_text( p.hud_byline, "By Airxzia" );
                airx_restore_text( p.hud_footer, "PS5 Remaster" );
                airx_restore_text( p.hud_sub, p.menu_last_sub );
                airx_restore_text( p.hud_list, p.menu_last_list );
                airx_restore_text( p.hud_hint, "D-Pad/L2/R2: Scroll\nX: Select | O: Back" );
            }
            airx_restore_text( p.airx_welcome, p.airx_welcome_text );
            airx_restore_text( p.airx_welcome_sub, "Press L2 + R3 to open" );
            airx_restore_text( p.airx_welcome_scroll, "D-Pad Up/Down to scroll - Hold L2 / R2 to auto-scroll" );
        }
    }
}

make_rect( x, y, w, h, col, alpha, sort )
{
    el = newclienthudelem( self );
    if ( !isdefined( el ) )
    {
        return el;
    }
    if ( self menu_is_splitscreen() )
    {
        el.horzalign = "user_left";
        el.vertalign = "user_top";
    }
    else
    {
        el.horzalign = "fullscreen";
        el.vertalign = "fullscreen";
    }
    el.alignx = "left";
    el.aligny = "top";
    el.x = x;
    el.y = y;
    el.color = col;
    el.alpha = alpha;
    el.sort = sort;
    el.archived = 0;
    el.hidewheninmenu = 0;
    el.foreground = 1;
    el setshader( "white", w, h );
    el.color = col;
    el.airx_a = alpha;
    return el;
}

make_text( x, y, scale, col, glow, galpha, alpha, sort, txt, font )
{
    el = newclienthudelem( self );
    if ( !isdefined( el ) )
    {
        return el;
    }
    if ( self menu_is_splitscreen() )
    {
        el.horzalign = "user_left";
        el.vertalign = "user_top";
    }
    else
    {
        el.horzalign = "fullscreen";
        el.vertalign = "fullscreen";
    }
    el.alignx = "left";
    el.aligny = "top";
    el.x = x;
    el.y = y;
    el.font = font;
    if ( scale < 1.0 ) scale = 1.0;
    el.fontscale = scale;
    el.color = col;
    el.glowcolor = glow;
    el.glowalpha = galpha;
    el.alpha = alpha;
    el.sort = sort;
    el.archived = 0;
    el.hidewheninmenu = 0;
    el.foreground = 1;
    airx_settext( el, txt );
    el.color = col;
    el.airx_a = alpha;
    return el;
}

menu_apply_theme()
{
    bg = ( 0.07, 0.02, 0.14 );
    bar = ( 0.06, 0.14, 0.94 );
    title = ( 1, 0.30, 0.85 );
    tglow = ( 0.12, 0.42, 1 );
    sub = ( 0.22, 0.35, 1 );
    lglow = ( 0.15, 0.22, 0.95 );

    if ( self.menu_theme == 1 )
    {
        bg = ( 0.08, 0.01, 0.02 );
        bar = ( 0.85, 0.08, 0.12 );
        title = ( 1, 0.25, 0.25 );
        tglow = ( 0.8, 0.05, 0.1 );
        sub = ( 0.95, 0.55, 0.55 );
        lglow = ( 0.65, 0.05, 0.08 );
    }
    else if ( self.menu_theme == 2 )
    {
        bg = ( 0.02, 0.09, 0.04 );
        bar = ( 0.08, 0.72, 0.22 );
        title = ( 0.35, 1, 0.45 );
        tglow = ( 0.05, 0.65, 0.18 );
        sub = ( 0.45, 0.95, 0.55 );
        lglow = ( 0.05, 0.55, 0.18 );
    }
    else if ( self.menu_theme == 3 )
    {
        bg = ( 0.02, 0.06, 0.14 );
        bar = ( 0.05, 0.68, 0.92 );
        title = ( 1, 0.32, 0.86 );
        tglow = ( 0.05, 0.8, 1 );
        sub = ( 0.35, 0.88, 1 );
        lglow = ( 0.06, 0.55, 0.85 );
    }
    else if ( self.menu_theme == 4 )
    {
        bg = ( 0.05, 0.05, 0.05 );
        bar = ( 1, 0.48, 0 );
        title = ( 1, 0.55, 0.05 );
        tglow = ( 0.9, 0.35, 0 );
        sub = ( 1, 0.70, 0.25 );
        lglow = ( 0.65, 0.30, 0 );
    }

    if ( isdefined( self.hud_bg ) ) self.hud_bg.color = bg;
    if ( isdefined( self.hud_bar ) ) self.hud_bar.color = bar;
    if ( isdefined( self.hud_title ) )
    {
        self.hud_title.color = title;
        self.hud_title.glowcolor = tglow;
    }
    if ( isdefined( self.hud_byline ) ) self.hud_byline.color = sub;
    if ( isdefined( self.hud_sub ) ) self.hud_sub.color = sub;
    if ( isdefined( self.hud_list ) ) self.hud_list.glowcolor = lglow;
}

menu_all_elems()
{
    list = [];
    list[list.size] = self.hud_bg;
    list[list.size] = self.hud_bar;
    list[list.size] = self.hud_title;
    list[list.size] = self.hud_byline;
    list[list.size] = self.hud_sub;
    list[list.size] = self.hud_list;
    list[list.size] = self.hud_footer;
    list[list.size] = self.hud_hint;
    return list;
}

menu_open_ui()
{
    if ( self.menu_open || self.menu_closing )
    {
        return;
    }
    self menu_capture_weapon();
    self.menu_pending_weapon = undefined;
    self disableweapons();
    self allowjump( 0 );
    self allowcrouch( 0 );
    self allowprone( 0 );

    w = self.menu_w;
    x = self.menu_x;
    self.hud_bg = self make_rect( x, 0, w, 480, ( 0.07, 0.02, 0.14 ), 0.62, 1 );
    self.hud_bar = self make_rect( x, self.menu_list_y + self.menu_bar_offset, w, self.menu_bar_h, ( 0.06, 0.14, 0.94 ), 0.90, 2 );
    self.hud_title = self make_text( x + 6, 12, 2.0, ( 1, 0.30, 0.85 ), ( 0.12, 0.42, 1 ), 0.85, 1, 4, "Jiggy Menu v1.0", "objective" );
    self.hud_byline = self make_text( x + 6, 43, 1.05, ( 0.22, 0.35, 1 ), ( 0.10, 0.15, 0.85 ), 0.35, 1, 4, "By Airxzia", "default" );
    self.hud_sub = self make_text( x + 6, 58, 1.0, ( 0.22, 0.35, 1 ), ( 0.10, 0.15, 0.85 ), 0.35, 1, 4, "", "default" );
    self.hud_list = self make_text( x + 6, self.menu_list_y, 1.22, ( 1, 1, 1 ), ( 0.15, 0.22, 0.95 ), 0.55, 1, 4, "", "default" );
    self.hud_footer = self make_text( x + 6, 412, 1.0, ( 0.62, 0.60, 0.75 ), ( 0, 0, 0 ), 0, 0.75, 4, "PS5 Remaster", "small" );
    self.hud_hint = self make_text( x + 6, 430, 1.0, ( 0.78, 0.82, 0.96 ), ( 0, 0, 0 ), 0, 0.85, 4, "D-Pad/L2/R2: Scroll\nX: Select | O: Back", "small" );

    self.menu_scroll_dir = 0;
    self.menu_scroll_frames = 0;
    self.menu_scroll_repeat = 0;
    self.menu_scroll_block_x = 0;
    self.menu_scroll_block_o = 0;
    self.menu_ignore_l2 = 0;
    self.menu_ignore_r2 = 0;
    if ( self menu_l2_pressed() ) self.menu_ignore_l2 = 1;
    if ( self menu_r2_pressed() ) self.menu_ignore_r2 = 1;
    self.menu_dpad_time = -1;
    self menu_apply_theme();
    self.menu_open = 1;
    page = self.menu_page;
    if ( page == 20 && !isdefined( self.airx_selected_player ) )
        page = 18;
    if ( ( page == 16 && self.menu_access < 4 ) || ( ( page == 18 || page == 19 || page == 20 ) && self.menu_access < 3 ) )
        page = 0;
    self menu_load_page( page, 1 );
    if ( isdefined( self.hud_bar ) )
    {
        self.hud_bar.y = self menu_bar_y();
    }

    elems = self menu_all_elems();
    for ( i = 0; i < elems.size; i++ )
    {
        if ( isdefined( elems[i] ) )
        {
            target = elems[i].airx_a;
            elems[i].alpha = 0;
            elems[i] fadeovertime( 0.20 );
            elems[i].alpha = target;
        }
    }
}

menu_close_ui()
{
    if ( !self.menu_open )
    {
        return;
    }
    self.menu_open = 0;
    self.menu_cursor[self.menu_page] = self.menu_cur;
    self.menu_closing = 1;
    if ( !isdefined( self.mod_ufo ) || !self.mod_ufo )
    {
        if ( self attackbuttonpressed() )
            self thread menu_restore_weapons_later();
        else
            self enableweapons();
    }
    if ( !isdefined( self.mod_ufo ) || !self.mod_ufo )
    {
        if ( !self attackbuttonpressed() )
            self menu_apply_pending_weapon();
    }
    self allowjump( 1 );
    self allowcrouch( 1 );
    self allowprone( 1 );

    elems = self menu_all_elems();
    for ( i = 0; i < elems.size; i++ )
    {
        if ( isdefined( elems[i] ) )
        {
            elems[i] fadeovertime( 0.18 );
            elems[i].alpha = 0;
        }
    }
    wait 0.20;
    for ( i = 0; i < elems.size; i++ )
    {
        if ( isdefined( elems[i] ) )
        {
            elems[i] destroy();
        }
    }
    self.menu_closing = 0;
}

menu_back()
{
    self.menu_cursor[self.menu_page] = self.menu_cur;
    if ( self.menu_page == 0 )
    {
        self menu_close_ui();
    }
    else if ( self.menu_page == 20 )
    {
        self menu_load_page( 18 );
    }
    else
    {
        self menu_load_page( 0 );
    }
}

menu_bar_y()
{
    return self.menu_list_y + self.menu_bar_offset + ( self.menu_cur * self.menu_row_h );
}

menu_slide_bar()
{
    if ( !isdefined( self.hud_bar ) )
        return;
    // Cancel any remaining glide when changing or refreshing a page.
    if ( isdefined( self.menu_bar_gliding ) && self.menu_bar_gliding )
    {
        self.hud_bar moveovertime( 0.06 );
        self.menu_bar_gliding = 0;
    }
    self.hud_bar.y = self menu_bar_y();
}

menu_move( dir )
{
    if ( self.menu_count <= 0 )
    {
        return;
    }
    previous = self.menu_cur;
    self.menu_cur = self.menu_cur + dir;
    if ( self.menu_cur < 0 )
    {
        self.menu_cur = self.menu_count - 1;
    }
    if ( self.menu_cur >= self.menu_count )
    {
        self.menu_cur = 0;
    }
    self.menu_cursor[self.menu_page] = self.menu_cur;
    if ( isdefined( self.hud_bar ) && self.menu_cur == previous + dir )
    {
        self.hud_bar moveovertime( 0.06 );
        self.hud_bar.y = self menu_bar_y();
        self.menu_bar_gliding = 1;
    }
    else
        self menu_slide_bar();
}

onoff( v )
{
    if ( isdefined( v ) && v )
    {
        return " [ON]";
    }
    return " [OFF]";
}

access_tag( p )
{
    if ( p menu_is_host() ) return " [HOST]";
    if ( !isdefined( p.menu_access ) || p.menu_access == 0 ) return "";
    if ( p.menu_access == 1 ) return " [VER]";
    if ( p.menu_access == 2 ) return " [VIP]";
    if ( p.menu_access >= 3 ) return " [ADM]";
    return "";
}

menu_fit_name( name, limit )
{
    if ( !isdefined( name ) )
        return "";
    if ( name.size <= limit )
        return name;
    return getsubstr( name, 0, limit - 2 ) + "..";
}

menu_set_rows( subtitle, list, keep_cur )
{
    if ( self.menu_page == 0 ) subtitle = "";
    self.menu_last_sub = subtitle;
    airx_settext( self.hud_sub, subtitle );
    self.menu_count = list.size;
    self.menu_cur = 0;
    if ( isdefined( self.menu_cursor[self.menu_page] ) )
        self.menu_cur = self.menu_cursor[self.menu_page];
    if ( self.menu_cur >= self.menu_count )
        self.menu_cur = self.menu_count - 1;
    if ( self.menu_cur < 0 )
        self.menu_cur = 0;
    self.menu_cursor[self.menu_page] = self.menu_cur;

    joined = "";
    for ( i = 0; i < list.size; i++ )
    {
        if ( i > 0 )
            joined = joined + "\n";
        joined = joined + list[i];
    }
    self.menu_lines = list;
    self.menu_last_list = joined;
    airx_settext( self.hud_list, joined );
    self menu_slide_bar();
}

menu_load_page( page, keep_cur )
{
    self.menu_cursor[self.menu_page] = self.menu_cur;
    self.menu_page = page;
    opts = [];

    if ( page == 0 )
    {
        opts[0] = "Main Mods";
        opts[1] = "Gangsta Mods";
        opts[2] = "Points & Perks";
        opts[3] = "Visions";
        opts[4] = "Weapons";
        opts[5] = "Player Effects";
        opts[6] = "Game Settings";
        opts[7] = "Messages";
        opts[8] = "Aimbots";
        opts[9] = "Bullets";
        opts[10] = "Models";
        opts[11] = "Power-Ups";
        opts[12] = "Spawnables";
        opts[13] = "Zombie Controls";
        opts[14] = "Trolling";
        opts[15] = "Host Only";
        opts[16] = "Menu Settings";
        opts[17] = "Clients Menu";
        opts[18] = "All Clients";
        opts[19] = "Credits";
        self menu_set_rows( "By Airxzia", opts, keep_cur );
    }
    else if ( page == 1 )
    {
        opts[0] = "God Mode" + onoff( self.mod_god );
        opts[1] = "Infinite Ammo" + onoff( self.mod_ammo );
        opts[2] = "UFO / Noclip" + onoff( self.mod_ufo );
        opts[3] = "Super Speed" + onoff( self.mod_speed );
        opts[4] = "Invisible" + onoff( self.mod_invis );
        opts[5] = "3rd Person" + onoff( self.mod_3rd );
        opts[6] = "All Perks";
        opts[7] = "Give Max Ammo";
        opts[8] = "Pro-Mod FOV (100)";
        opts[9] = "120 FOV";
        opts[10] = "Default FOV (65)";
        opts[11] = "Multi-Jump" + onoff( self.mod_mjump );
        opts[12] = "Save Position";
        opts[13] = "Load Position";
        opts[14] = "Self Revive";
        opts[15] = "Suicide";
        self menu_set_rows( "Main Mods", opts, keep_cur );
    }
    else if ( page == 2 )
    {
        opts[0] = "Jetpack" + onoff( self.mod_jetpack );
        opts[1] = "PHD Flopper" + onoff( self.mod_phd );
        opts[2] = "Electric Cherry" + onoff( self.mod_cherry );
        opts[3] = "Earthquake";
        opts[4] = "Rapid Fire" + onoff( self.mod_rapid );
        opts[5] = "Auto Dropshot" + onoff( self.mod_drop );
        opts[6] = "Teleport Crosshair";
        opts[7] = "Super Health (5000)";
        opts[8] = "Quick Mods Bundle";
        barrier = 0;
        if ( isdefined( self.airx_barrier_disabled ) ) barrier = self.airx_barrier_disabled;
        opts[9] = "Disable Death Barrier" + onoff( barrier );
        self menu_set_rows( "Gangsta Mods", opts, keep_cur );
    }
    else if ( page == 3 )
    {
        opts[0] = "+10,000 Points";
        opts[1] = "+100,000 Points";
        opts[2] = "Max Points (1M)";
        opts[3] = "Reset Points";
        opts[4] = "Juggernog";
        opts[5] = "Quick Revive";
        opts[6] = "Speed Cola";
        opts[7] = "Double Tap";
        opts[8] = "Stamin-Up";
        opts[9] = "Mule Kick";
        opts[10] = "Deadshot";
        opts[11] = "Tombstone";
        opts[12] = "Clear All Perks";
        opts[13] = "Restart Map";
        self menu_set_rows( "Points & Perks", opts, keep_cur );
    }
    else if ( page == 4 )
    {
        opts[0] = "Default Vision";
        opts[1] = "Black & White";
        opts[2] = "Infrared";
        opts[3] = "Last Stand";
        opts[4] = "Turned";
        opts[5] = "Flare";
        opts[6] = "Screen Blur" + onoff( self.mod_blur );
        opts[7] = "Flash All Players";
        self menu_set_rows( "Visions", opts, keep_cur );
    }
    else if ( page == 5 )
    {
        opts[0] = "Pack-a-Punch Current";
        opts[1] = "Ray Gun";
        opts[2] = "Ray Gun Mk2";
        opts[3] = "Galil";
        opts[4] = "HAMR";
        opts[5] = "RPD";
        opts[6] = "Python";
        opts[7] = "AK74u";
        opts[8] = "DSR-50";
        opts[9] = "Barrett M82A1";
        opts[10] = "Executioner";
        opts[11] = "M1911";
        opts[12] = "RPG";
        opts[13] = "War Machine";
        opts[14] = "Monkey Bombs";
        opts[15] = "Bowie Knife";
        opts[16] = "Take All Weapons";
        self menu_set_rows( "Weapons", opts, keep_cur );
    }
    else if ( page == 6 )
    {
        opts[0] = "Fire Man" + onoff( self.mod_fx == 1 );
        opts[1] = "Electric Man" + onoff( self.mod_fx == 2 );
        opts[2] = "Blood Man" + onoff( self.mod_fx == 3 );
        opts[3] = "Pack-a-Punch Aura" + onoff( self.mod_fx == 4 );
        opts[4] = "Nuke Aura" + onoff( self.mod_fx == 5 );
        opts[5] = "Exploding Feet" + onoff( self.mod_fx == 6 );
        opts[6] = "Stop All FX";
        self menu_set_rows( "Player Effects", opts, keep_cur );
    }
    else if ( page == 7 )
    {
        opts[0] = "Low Gravity" + onoff( level.airx_lowgrav );
        opts[1] = "Super Jump" + onoff( level.airx_superjump );
        opts[2] = "Slow Motion" + onoff( level.airx_slowmo );
        opts[3] = "Fast Motion" + onoff( level.airx_fastmo );
        opts[4] = "Normal Timescale";
        opts[5] = "Super Speed Lobby" + onoff( level.airx_lobbyspeed );
        opts[6] = "Restart Match";
        opts[7] = "End Game";
        self menu_set_rows( "Game Settings", opts, keep_cur );
    }
    else if ( page == 8 )
    {
        opts[0] = "Welcome Banner";
        opts[1] = "Announce Host";
        opts[2] = "Controls Hint";
        opts[3] = "Say: Jiggy Menu v1.0";
        opts[4] = "Say: By Airxzia";
        opts[5] = "Say: Who Wants Menu?";
        opts[6] = "Say: GG Boys";
        opts[7] = "Chat Spammer" + onoff( self.troll_spam );
        self menu_set_rows( "Messages", opts, keep_cur );
    }
    else if ( page == 9 )
    {
        opts[0] = "ADS Zombie Aimbot" + onoff( self.mod_aim_ads );
        opts[1] = "Unfair Aimbot" + onoff( self.mod_aim_unfair );
        opts[2] = "Auto-Kill Aura" + onoff( self.mod_aim_auto );
        opts[3] = "Disable All Aimbots";
        self menu_set_rows( "Aimbots", opts, keep_cur );
    }
    else if ( page == 10 )
    {
        opts[0] = "Explosive Bullets" + onoff( self.mod_bullet == 1 );
        opts[1] = "Ray Gun Bullets" + onoff( self.mod_bullet == 2 );
        opts[2] = "RPG Bullets" + onoff( self.mod_bullet == 3 );
        opts[3] = "Teleport Gun" + onoff( self.mod_bullet == 4 );
        opts[4] = "Earthquake Gun" + onoff( self.mod_bullet == 5 );
        opts[5] = "Fire Bullets" + onoff( self.mod_bullet == 6 );
        opts[6] = "Stop Modded Bullets";
        self menu_set_rows( "Bullets", opts, keep_cur );
    }
    else if ( page == 11 )
    {
        opts[0] = "Reset Model";
        opts[1] = "Teddy Bear";
        opts[2] = "Insta-Kill Skull";
        opts[3] = "Nuke Bomb";
        opts[4] = "Double Points";
        opts[5] = "Max Ammo Can";
        opts[6] = "Carpenter";
        opts[7] = "Ray Gun Prop";
        opts[8] = "Monkey Bomb";
        opts[9] = "Riot Shield";
        opts[10] = "Zombie Body";
        self menu_set_rows( "Models", opts, keep_cur );
    }
    else if ( page == 12 )
    {
        opts[0] = "Drop Max Ammo";
        opts[1] = "Drop Insta-Kill";
        opts[2] = "Drop Double Points";
        opts[3] = "Drop Nuke";
        opts[4] = "Drop Carpenter";
        opts[5] = "Drop Fire Sale";
        opts[6] = "Drop All Power-Ups";
        self menu_set_rows( "Power-Ups", opts, keep_cur );
    }
    else if ( page == 13 )
    {
        opts[0] = "Spawn Teddy Bear";
        opts[1] = "Spawn Nuke Prop";
        opts[2] = "Spawn Ray Gun Prop";
        opts[3] = "Spawn Monkey Prop";
        opts[4] = "Spawn Sky Platform";
        opts[5] = "Explosion Crosshair";
        opts[6] = "Delete Spawned Props";
        opts[7] = "Teleport to Skybase";
        opts[8] = "Delete Skybase";
        self menu_set_rows( "Spawnables", opts, keep_cur );
    }
    else if ( page == 14 )
    {
        opts[0] = "Kill All Zombies";
        opts[1] = "Freeze Zombies" + onoff( level.airx_zfreeze );
        opts[2] = "Zombies -> Crosshair";
        opts[3] = "Zombies -> Me";
        opts[4] = "One-Shot Zombies";
        opts[5] = "Next Round (+1)";
        opts[6] = "Skip +5 Rounds";
        opts[7] = "Skip +10 Rounds";
        opts[8] = "Show Zombie Count";
        self menu_set_rows( "Zombie Controls", opts, keep_cur );
    }
    else if ( page == 15 )
    {
        t = self troll_target();
        opts[0] = "Chat Spammer" + onoff( self.troll_spam );
        opts[1] = "Freeze Target" + onoff( t.troll_frozen );
        opts[2] = "Send To Space";
        opts[3] = "Spin Target" + onoff( t.troll_spin );
        opts[4] = "Flash Screen";
        opts[5] = "Take Weapons";
        opts[6] = "Launch High";
        opts[7] = "Blur Target";
        self menu_set_rows( "Trolling", opts, keep_cur );
    }
    else if ( page == 16 )
    {
        opts[0] = "Force Host";
        opts[1] = "Print My Origin";
        opts[2] = "Print My Angles";
        opts[3] = "Overflow Status";
        opts[4] = "Clean Overflow Now";
        opts[5] = "Toggle Game HUD" + onoff( self.mod_hud_hidden );
        opts[6] = "Reset Non-Host Access";
        opts[7] = "Restart Map";
        self menu_set_rows( "Host Only", opts, keep_cur );
    }
    else if ( page == 17 )
    {
        opts[0] = "Jiggy Classic Purple";
        opts[1] = "Dark Crimson";
        opts[2] = "Emerald Matrix";
        opts[3] = "Cyber Cyan";
        opts[4] = "BO2 Amber";
        opts[5] = "Close Menu";
        opts[6] = "Button Debug (dev)" + onoff( self.menu_debug );
        self menu_set_rows( "Menu Settings", opts, keep_cur );
    }
    else if ( page == 18 )
    {
        if ( isdefined( level.players ) )
        {
            for ( i = 0; i < level.players.size && i < 18; i++ )
            {
                p = level.players[i];
                tag = access_tag( p );
                opts[i] = menu_fit_name( p.name, 25 - tag.size ) + tag;
            }
        }
        if ( opts.size == 0 )
        {
            opts[0] = "No Players";
        }
        self menu_set_rows( "Clients", opts, keep_cur );
    }
    else if ( page == 19 )
    {
        opts[0] = "Give All Verified";
        opts[1] = "Give All VIP";
        opts[2] = "Remove All Access";
        opts[3] = "God Mode All";
        opts[4] = "+10,000 Points All";
        opts[5] = "All Perks To All";
        opts[6] = "Revive All";
        opts[7] = "Teleport All To Me";
        opts[8] = "Freeze All";
        opts[9] = "Unfreeze All";
        opts[10] = "Send All To Space";
        opts[11] = "Take All Weapons";
        opts[12] = "Flash All";
        self menu_set_rows( "All Clients", opts, keep_cur );
    }
    else if ( page == 20 )
    {
        t = self troll_target();
        opts[0] = "Give Verified";
        opts[1] = "Give VIP";
        opts[2] = "Give Admin";
        opts[3] = "Remove Access";
        opts[4] = "God Mode" + onoff( t.mod_god );
        opts[5] = "Give +10,000 Points";
        opts[6] = "Give All Perks";
        opts[7] = "Revive Player";
        opts[8] = "Teleport To Me";
        opts[9] = "Teleport Me -> Player";
        opts[10] = "Freeze" + onoff( t.troll_frozen );
        opts[11] = "Send To Space";
        opts[12] = "Spin" + onoff( t.troll_spin );
        opts[13] = "Flash Screen";
        opts[14] = "Take Weapons";
        opts[15] = "Kill Player";
        opts[16] = "Kick Player";
        tag = access_tag( t );
        self menu_set_rows( menu_fit_name( t.name, 25 - tag.size ) + tag, opts, keep_cur );
    }
    else if ( page == 21 )
    {
        opts[0] = "Jiggy Menu v1.0";
        opts[1] = "PS5 Remaster by Airxzia";
        opts[2] = "";
        opts[3] = "github.com/";
        opts[4] = "ScruffyPoodle938";
        self menu_set_rows( "Credits", opts, keep_cur );
    }
    if ( isdefined( self.hud_list ) )
    {
        self.hud_list.fontscale = 1.22;
    }
}

menu_message( msg )
{
    if ( isdefined( self.menu_feedback_active ) && self.menu_feedback_active )
    {
        self.menu_feedback_msgs[self.menu_feedback_msgs.size] = msg;
        return;
    }
    self iprintln( msg );
}

menu_line_state( line )
{
    n = line.size;
    if ( n >= 5 )
    {
        if ( getsubstr( line, n - 5, n ) == " [ON]" )
            return 1;
    }
    if ( n >= 6 )
    {
        if ( getsubstr( line, n - 6, n ) == " [OFF]" )
            return 2;
    }
    return 0;
}

menu_select()
{
    p = self.menu_page;
    c = self.menu_cur;
    if ( !isdefined( self.menu_lines ) || c < 0 || c >= self.menu_lines.size )
    {
        self menu_select_action();
        return;
    }

    label = self.menu_lines[c];
    state = menu_line_state( label );
    if ( state == 1 ) label = getsubstr( label, 0, label.size - 5 );
    if ( state == 2 ) label = getsubstr( label, 0, label.size - 6 );

    target = undefined;
    if ( p == 20 ) target = self.airx_selected_player;
    else if ( p == 15 && c != 0 ) target = self troll_target();
    display_label = label;
    if ( isdefined( target ) && target != self && isdefined( target.name ) )
        display_label = label + " (" + menu_fit_name( target.name, 16 ) + ")";
    if ( label == "" ) label = "Credits";

    log_label = menu_log_clean( label );
    if ( isdefined( target ) && isdefined( target.clientid ) )
        log_label = log_label + " @client" + target.clientid;
    if ( !self menu_is_host() )
        log_label = log_label + " by" + self.clientid;

    // Record before executing so a crash still identifies the selected action.
    log_state = "SELECTED";
    if ( state == 1 ) log_state = "requested OFF";
    if ( state == 2 ) log_state = "requested ON";
    log_seq = menu_log_add( log_label + " " + log_state );

    self.menu_feedback_msgs = [];
    self.menu_feedback_active = 1;
    self menu_select_action();
    if ( !isdefined( self ) )
        return;
    self.menu_feedback_active = 0;
    msgs = self.menu_feedback_msgs;
    self.menu_feedback_msgs = [];

    failed = 0;
    detail = "";
    for ( i = 0; i < msgs.size; i++ )
    {
        msg = msgs[i];
        if ( detail == "" ) detail = "" + msg;
        is_error = 0;
        if ( msg.size >= 2 )
        {
            if ( getsubstr( msg, 0, 2 ) == "^1" )
                is_error = 1;
        }
        if ( is_error )
        {
            normal = 0;
            if ( p == 5 && c == 16 && msg == "^1Weapons Taken" ) normal = 1;
            if ( p == 3 && c == 12 && msg == "^1Perks Cleared" ) normal = 1;
            if ( p == 20 && c == 15 && msg.size >= 9 )
                if ( getsubstr( msg, 0, 9 ) == "^1Killed:" ) normal = 1;
            if ( p == 20 && c == 16 && msg.size >= 9 )
                if ( getsubstr( msg, 0, 9 ) == "^1Kicked:" ) normal = 1;
            if ( !normal )
            {
                failed = 1;
                detail = msg;
            }
        }
    }

    hint = "";
    if ( menu_needs_hint( p, c ) )
        hint = menu_usage_hint( p, c );
    log_state = "ACTION";
    feedback = display_label + " done";
    if ( hint != "" )
        feedback = display_label + " - " + hint;
    if ( p == 0 )
        log_state = "OPEN";
    if ( p == 18 )
        log_state = "OPEN CLIENT";
    if ( state != 0 && !failed && self.menu_page == p && c < self.menu_lines.size )
    {
        after = menu_line_state( self.menu_lines[c] );
        if ( after == 1 )
        {
            feedback = display_label + " ^2Enabled";
            if ( hint != "" )
                feedback = feedback + "^7 - " + hint;
            log_state = "ON";
        }
        else
        {
            feedback = display_label + " ^1Disabled";
            log_state = "OFF";
        }
    }

    if ( p == 1 && c == 7 && msgs.size == 0 )
    {
        failed = 1;
        detail = "^1No weapon held";
    }
    if ( p == 11 && c >= 0 && c <= 10 && !failed )
        feedback = hint;
    if ( failed )
    {
        log_state = "FAILED";
        self iprintln( display_label + " ^1FAILED^7 - " + detail );
    }
    else
    {
        if ( p != 0 && p != 18 && p != 21 && !( p == 17 && c == 5 ) )
            self iprintln( feedback );
        if ( p == 1 && c == 2 && log_state == "ON" )
            self iprintln( "Close menu: R2/Sprint forward, L2 back, X up, O down" );
        else if ( ( ( p == 8 && c == 7 ) || ( p == 15 && c == 0 ) ) && self.troll_spam && detail != "" )
            self iprintln( detail );
        else if ( detail != "" && ( ( p == 16 && c >= 1 && c <= 3 ) || ( p == 14 && ( c == 0 || c == 2 || c == 3 || c == 8 ) ) || ( p == 3 && c >= 4 && c <= 11 ) || ( p == 5 && c >= 1 && c <= 15 && issubstr( detail, "Max Ammo:" ) ) ) )
            self iprintln( detail );
    }
    logged = log_label + " " + log_state;
    if ( failed ) logged = logged + ": " + menu_log_clean( "" + detail );
    menu_log_update( log_seq, logged );
}

menu_block_selection()
{
    // Any X or Circle pressed during scrolling must be released before selecting.
    if ( self jumpbuttonpressed() )
        self.menu_scroll_block_x = 1;
    if ( self stancebuttonpressed() )
        self.menu_scroll_block_o = 1;
}

menu_raw_button( name )
{
    // Stock _createfx uses generic button reads for the local host controller.
    // In split screen, read the primary local player only, and never let a
    // generic read decide access for the second local player.
    if ( self menu_is_splitscreen() )
    {
        if ( !self menu_is_host() )
        {
            return 0;
        }
        primary = self menu_split_primary();
        if ( isdefined( primary ) && primary buttonpressed( name ) )
        {
            return 1;
        }
        return 0;
    }
    if ( self menu_is_host() )
    {
        if ( self buttonpressed( name ) )
            return 1;
    }
    return 0;
}

menu_l2_pressed()
{
    if ( self adsbuttonpressed() ) return 1;
    return self menu_raw_button( "BUTTON_LTRIG" );
}

menu_r2_pressed()
{
    if ( self attackbuttonpressed() ) return 1;
    return self menu_raw_button( "BUTTON_RTRIG" );
}

menu_r3_pressed()
{
    if ( self meleebuttonpressed() ) return 1;
    return self menu_raw_button( "BUTTON_RSTICK" );
}

menu_dpad_tap( dir, down )
{
    previous = 0;
    if ( dir < 0 )
    {
        if ( isdefined( self.menu_up_active ) ) previous = self.menu_up_active;
        self.menu_up_active = down;
    }
    else
    {
        if ( isdefined( self.menu_down_active ) ) previous = self.menu_down_active;
        self.menu_down_active = down;
    }
    if ( down && !previous && self.menu_open && self.menu_access >= 1 )
    {
        self menu_dpad_move( dir );
        self.menu_dpad_time = gettime();
        self menu_block_selection();
    }
}

// D-pad taps move the highlight immediately. L2/R2 continue to use menu_move().
menu_dpad_move( dir )
{
    if ( self.menu_count <= 0 )
        return;
    next = self.menu_cur + dir;
    if ( next < 0 )
        next = self.menu_count - 1;
    else if ( next >= self.menu_count )
        next = 0;
    if ( isdefined( self.hud_bar ) )
    {
        self.menu_bar_gliding = 0;
        self.hud_bar.y = self.menu_list_y + self.menu_bar_offset + ( next * self.menu_row_h );
    }
    self.menu_cur = next;
    self.menu_cursor[self.menu_page] = next;
}

menu_dpad_loop()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        if ( self.menu_open )
        {
            up = 0;
            down = 0;
            if ( self actionslotonebuttonpressed() ) up = 1;
            else if ( self menu_raw_button( "DPAD_UP" ) ) up = 1;
            if ( self actionslottwobuttonpressed() ) down = 1;
            else if ( self menu_raw_button( "DPAD_DOWN" ) ) down = 1;
            self menu_dpad_tap( -1, up );
            self menu_dpad_tap( 1, down );
        }
        else
        {
            up = 0;
            down = 0;
            if ( self actionslotonebuttonpressed() ) up = 1;
            if ( self actionslottwobuttonpressed() ) down = 1;
            self.menu_up_active = up;
            self.menu_down_active = down;
        }
        wait 0.05;
    }
}

menu_debug_bit( value )
{
    if ( value ) return "1";
    return "0";
}

menu_debug_loop()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        if ( !isdefined( self.menu_debug ) || !self.menu_debug )
        {
            wait 0.05;
            continue;
        }
        l2_seen = 0;
        r2_seen = 0;
        raw_l2_seen = 0;
        raw_r2_seen = 0;
        up_seen = 0;
        down_seen = 0;
        raw_up_seen = 0;
        raw_down_seen = 0;
        start = gettime();
        for ( i = 0; i < 20; i++ )
        {
            if ( !self.menu_debug ) break;
            if ( self adsbuttonpressed() ) l2_seen++;
            if ( self attackbuttonpressed() ) r2_seen++;
            if ( self menu_raw_button( "BUTTON_LTRIG" ) ) raw_l2_seen++;
            if ( self menu_raw_button( "BUTTON_RTRIG" ) ) raw_r2_seen++;
            if ( self actionslotonebuttonpressed() ) up_seen++;
            if ( self actionslottwobuttonpressed() ) down_seen++;
            if ( self menu_raw_button( "DPAD_UP" ) ) raw_up_seen++;
            if ( self menu_raw_button( "DPAD_DOWN" ) ) raw_down_seen++;
            wait 0.05;
        }
        if ( self.menu_debug )
        {
            frames = 0;
            if ( isdefined( self.menu_scroll_frames ) ) frames = self.menu_scroll_frames;
            self iprintln( "D-Pad " + menu_debug_bit( self actionslotonebuttonpressed() ) + menu_debug_bit( self actionslottwobuttonpressed() )
                + " raw " + menu_debug_bit( self menu_raw_button( "DPAD_UP" ) ) + menu_debug_bit( self menu_raw_button( "DPAD_DOWN" ) )
                + " | L2 " + menu_debug_bit( self adsbuttonpressed() ) + "/" + menu_debug_bit( self menu_raw_button( "BUTTON_LTRIG" ) )
                + " R2 " + menu_debug_bit( self attackbuttonpressed() ) + "/" + menu_debug_bit( self menu_raw_button( "BUTTON_RTRIG" ) )
                + " | X " + menu_debug_bit( self jumpbuttonpressed() ) + " O " + menu_debug_bit( self stancebuttonpressed() )
                + " R3 " + menu_debug_bit( self meleebuttonpressed() ) );
            self iprintln( "Samples/20 D-Pad " + up_seen + "," + down_seen + " raw " + raw_up_seen + "," + raw_down_seen
                + " | L2 " + l2_seen + "/" + raw_l2_seen + " R2 " + r2_seen + "/" + raw_r2_seen
                + " | Hold " + frames );
        }
    }
}

menu_restore_weapons_later()
{
    self endon( "disconnect" );
    while ( !self.menu_open && self attackbuttonpressed() )
        wait 0.05;
    if ( !self.menu_open && !self.mod_ufo )
    {
        self enableweapons();
        self menu_apply_pending_weapon();
    }
}

menu_log_clean( txt )
{
    result = "";
    n = txt.size;
    if ( n > 80 ) n = 80;
    i = 0;
    // Only player names and dynamic messages can introduce delimiters.
    if ( !issubstr( txt, "|" ) && !issubstr( txt, ";" ) && !issubstr( txt, "\n" ) )
        return getsubstr( txt, 0, n );
    for ( i = 0; i < n; i++ )
    {
        ch = getsubstr( txt, i, i + 1 );
        if ( ch == "|" || ch == ";" || ch == "\n" ) ch = "/";
        result = result + ch;
    }
    return result;
}

menu_log_publish()
{
    value = "";
    for ( i = 0; i < level.airx_log.size; i++ )
    {
        if ( i > 0 ) value = value + ";";
        value = value + level.airx_log[i];
    }
    setdvar( "war_a", value );
}

menu_log_add( action )
{
    if ( !isdefined( level.airx_log_seq ) )
    {
        level.airx_log_seq = 0;
        level.airx_log = [];
    }
    level.airx_log_seq++;
    round = 0;
    if ( isdefined( level.round_number ) ) round = level.round_number;
    kept = [];
    start = 0;
    if ( level.airx_log.size >= 4 ) start = level.airx_log.size - 3;
    for ( i = start; i < level.airx_log.size; i++ )
        kept[kept.size] = level.airx_log[i];
    entry = "" + level.airx_log_seq + "|" + gettime() + "|" + round + "|" + action;
    if ( entry.size > 150 ) entry = getsubstr( entry, 0, 150 );
    kept[kept.size] = entry;
    level.airx_log = kept;
    menu_log_publish();
    return level.airx_log_seq;
}

menu_log_update( seq, action )
{
    for ( i = 0; i < level.airx_log.size; i++ )
    {
        parts = strtok( level.airx_log[i], "|" );
        if ( parts.size >= 4 )
        {
            if ( parts[0] == "" + seq )
            {
                entry = "" + parts[0] + "|" + parts[1] + "|" + parts[2] + "|" + action;
                if ( entry.size > 150 ) entry = getsubstr( entry, 0, 150 );
                level.airx_log[i] = entry;
                menu_log_publish();
                return;
            }
        }
    }
}

menu_select_action()
{
    p = self.menu_page;
    c = self.menu_cur;
    if ( p == 21 )
        return;

    if ( p == 0 )
    {
        if ( c == 15 && self.menu_access < 4 )
        {
            self menu_message( "^1Host Only" );
            return;
        }
        if ( ( c == 17 || c == 18 ) && self.menu_access < 3 )
        {
            self menu_message( "^1Admin / Host Only" );
            return;
        }
        if ( c == 19 )
        {
            self menu_load_page( 21 );
            return;
        }
        self menu_load_page( c + 1 );
        return;
    }

    if ( p == 1 )
    {
        if ( c == 0 ) self toggle_god( self );
        else if ( c == 1 ) self toggle_ammo();
        else if ( c == 2 ) self toggle_ufo();
        else if ( c == 3 ) self toggle_speed();
        else if ( c == 4 ) self toggle_invis();
        else if ( c == 5 ) self toggle_3rd();
        else if ( c == 6 ) self give_all_perks( self );
        else if ( c == 7 ) self give_cur_max_ammo();
        else if ( c == 8 ) { self setclientfov( 100 ); self menu_message( "^6FOV: 100" ); }
        else if ( c == 9 ) { self setclientfov( 120 ); self menu_message( "^6FOV: 120" ); }
        else if ( c == 10 ) { self setclientfov( 65 ); self menu_message( "^6FOV: Default" ); }
        else if ( c == 11 ) self toggle_mjump();
        else if ( c == 12 ) { self.saved_pos = self.origin; self menu_message( "^6Position Saved" ); }
        else if ( c == 13 )
        {
            if ( isdefined( self.saved_pos ) ) { self setorigin( self.saved_pos ); self menu_message( "^6Position Loaded" ); }
            else self menu_message( "^1No saved position" );
        }
        else if ( c == 14 ) self airx_revive( self );
        else if ( c == 15 ) self suicide();
        self menu_load_page( 1, 1 );
        return;
    }

    if ( p == 2 )
    {
        if ( c == 0 ) self toggle_jetpack();
        else if ( c == 1 ) self toggle_phd();
        else if ( c == 2 ) self toggle_cherry();
        else if ( c == 3 ) { earthquake( 0.6, 4, self.origin, 1000 ); self menu_message( "^6Earthquake!" ); }
        else if ( c == 4 ) self toggle_rapid();
        else if ( c == 5 ) self toggle_dropshot();
        else if ( c == 6 ) self teleport_crosshair();
        else if ( c == 7 ) { self.maxhealth = 5000; self.health = 5000; self menu_message( "^6Health: 5000" ); }
        else if ( c == 8 ) self do_quick_mods();
        else if ( c == 9 ) self toggle_death_barrier();
        self menu_load_page( 2, 1 );
        return;
    }

    if ( p == 3 )
    {
        if ( c == 0 ) { self airx_points( self, 10000 ); self menu_message( "^6+10,000 Points" ); }
        else if ( c == 1 ) { self airx_points( self, 100000 ); self menu_message( "^6+100,000 Points" ); }
        else if ( c == 2 ) { self.score = 1000000; self menu_message( "^6Max Points" ); }
        else if ( c == 3 ) { self.score = 500; self menu_message( "^6Points Reset" ); }
        else if ( c == 4 ) self give_one_perk( self, "specialty_armorvest", "Juggernog" );
        else if ( c == 5 ) self give_one_perk( self, "specialty_quickrevive", "Quick Revive" );
        else if ( c == 6 ) self give_one_perk( self, "specialty_fastreload", "Speed Cola" );
        else if ( c == 7 ) self give_one_perk( self, "specialty_rof", "Double Tap" );
        else if ( c == 8 ) self give_one_perk( self, "specialty_longersprint", "Stamin-Up" );
        else if ( c == 9 ) self give_one_perk( self, "specialty_additionalprimaryweapon", "Mule Kick" );
        else if ( c == 10 ) self give_one_perk( self, "specialty_deadshot", "Deadshot" );
        else if ( c == 11 ) self give_one_perk( self, "specialty_scavenger", "Tombstone" );
        else if ( c == 12 ) self airx_clear_perks();
        else if ( c == 13 ) map_restart( 0 );
        return;
    }

    if ( p == 4 )
    {
        if ( c == 0 ) self set_vision( "default", "Default" );
        else if ( c == 1 ) self set_vision( "bw", "Black & White" );
        else if ( c == 2 ) self set_vision( "infrared", "Infrared" );
        else if ( c == 3 ) self set_vision( "zombie_last_stand", "Last Stand" );
        else if ( c == 4 ) self set_vision( "zombie_turned", "Turned" );
        else if ( c == 5 ) self set_vision( "flare", "Flare" );
        else if ( c == 6 )
        {
            self.mod_blur = !self.mod_blur;
            if ( self.mod_blur ) self setblur( 6, 0.5 );
            else self setblur( 0, 0.5 );
            self menu_load_page( 4, 1 );
        }
        else if ( c == 7 ) self all_clients_flash();
        return;
    }

    if ( p == 5 )
    {
        if ( c == 0 ) self pap_current_weapon();
        else if ( c == 1 ) self give_zm_weapon( "ray_gun_zm", "Ray Gun" );
        else if ( c == 2 ) self give_zm_weapon( "raygun_mark2_zm", "Ray Gun Mk2" );
        else if ( c == 3 ) self give_zm_weapon( "galil_zm", "Galil" );
        else if ( c == 4 ) self give_zm_weapon( "hamr_zm", "HAMR" );
        else if ( c == 5 ) self give_zm_weapon( "rpd_zm", "RPD" );
        else if ( c == 6 ) self give_zm_weapon( "python_zm", "Python" );
        else if ( c == 7 ) self give_zm_weapon( "ak74u_zm", "AK74u" );
        else if ( c == 8 ) self give_zm_weapon( "dsr50_zm", "DSR-50" );
        else if ( c == 9 ) self give_zm_weapon( "barretm82_zm", "Barrett M82A1" );
        else if ( c == 10 ) self give_zm_weapon( "judge_zm", "Executioner" );
        else if ( c == 11 ) self give_zm_weapon( "m1911_zm", "M1911" );
        else if ( c == 12 ) self give_zm_weapon( "usrpg_zm", "RPG" );
        else if ( c == 13 ) self give_zm_weapon( "m32_zm", "War Machine" );
        else if ( c == 14 ) self give_zm_weapon( "cymbal_monkey_zm", "Monkey Bombs" );
        else if ( c == 15 ) self give_zm_weapon( "bowie_knife_zm", "Bowie Knife" );
        else if ( c == 16 ) { self takeallweapons(); self.menu_last_weapon = undefined; self.menu_pending_weapon = undefined; self menu_message( "^1Weapons Taken" ); }
        return;
    }

    if ( p == 6 )
    {
        if ( c == 6 ) self set_player_fx( 0 );
        else self set_player_fx( c + 1 );
        self menu_load_page( 6, 1 );
        return;
    }

    if ( p == 7 )
    {
        if ( c == 0 )
        {
            level.airx_lowgrav = !level.airx_lowgrav;
            if ( level.airx_lowgrav ) setdvar( "bg_gravity", "200" );
            else setdvar( "bg_gravity", "800" );
        }
        else if ( c == 1 )
        {
            level.airx_superjump = !level.airx_superjump;
            if ( level.airx_superjump ) setdvar( "jump_height", "120" );
            else setdvar( "jump_height", "39" );
        }
        else if ( c == 2 )
        {
            level.airx_slowmo = !level.airx_slowmo;
            level.airx_fastmo = 0;
            if ( level.airx_slowmo ) setdvar( "timescale", "0.5" );
            else setdvar( "timescale", "1" );
        }
        else if ( c == 3 )
        {
            level.airx_fastmo = !level.airx_fastmo;
            level.airx_slowmo = 0;
            if ( level.airx_fastmo ) setdvar( "timescale", "1.5" );
            else setdvar( "timescale", "1" );
        }
        else if ( c == 4 )
        {
            level.airx_slowmo = 0;
            level.airx_fastmo = 0;
            setdvar( "timescale", "1" );
        }
        else if ( c == 5 )
        {
            level.airx_lobbyspeed = !level.airx_lobbyspeed;
            if ( level.airx_lobbyspeed ) setdvar( "g_speed", "350" );
            else setdvar( "g_speed", "190" );
        }
        else if ( c == 6 ) map_restart( 0 );
        else if ( c == 7 ) exitlevel( 0 );
        self menu_load_page( 7, 1 );
        return;
    }

    if ( p == 8 )
    {
        if ( c >= 0 && c <= 6 )
        {
            if ( c == 0 ) self.last_say_msg = "^6Jiggy Menu v1.0 ^7- By Airxzia";
            else if ( c == 1 ) self.last_say_msg = "^5Host: ^7" + self.name;
            else if ( c == 2 ) self.last_say_msg = "^6L2+R3 Open ^7| ^5Up/Dn Move ^7| ^2X Pick ^7| ^1O Back";
            else if ( c == 3 ) self.last_say_msg = "Jiggy Menu v1.0";
            else if ( c == 4 ) self.last_say_msg = "By Airxzia";
            else if ( c == 5 ) self.last_say_msg = "Who wants menu access?";
            else if ( c == 6 ) self.last_say_msg = "GG Boys!";

            if ( c < 3 ) self broadcast_bold( self.last_say_msg );
            else self menu_say_visible( self.last_say_msg );
        }
        else if ( c == 7 ) { self toggle_chat_spam(); self menu_load_page( 8, 1 ); }
        return;
    }

    if ( p == 9 )
    {
        if ( c == 0 ) self toggle_aim_ads();
        else if ( c == 1 ) self toggle_aim_unfair();
        else if ( c == 2 ) self toggle_aim_auto();
        else if ( c == 3 ) self stop_all_aimbots();
        self menu_load_page( 9, 1 );
        return;
    }

    if ( p == 10 )
    {
        if ( c == 6 ) self set_bullet_mode( 0 );
        else self set_bullet_mode( c + 1 );
        self menu_load_page( 10, 1 );
        return;
    }

    if ( p == 11 )
    {
        if ( c == 0 ) self airx_reset_model();
        else if ( c == 1 ) self apply_model( "zombie_teddybear", "Teddy Bear" );
        else if ( c == 2 ) self apply_model( "zombie_skull", "Insta-Kill Skull" );
        else if ( c == 3 ) self apply_model( "zombie_bomb", "Nuke Bomb" );
        else if ( c == 4 ) self apply_model( "zombie_x2_icon", "Double Points" );
        else if ( c == 5 ) self apply_model( "zombie_ammocan", "Max Ammo Can" );
        else if ( c == 6 ) self apply_model( "zombie_carpenter", "Carpenter" );
        else if ( c == 7 ) self apply_model( "t6_wpn_zmb_raygun_world", "Ray Gun" );
        else if ( c == 8 ) self apply_model( "t6_wpn_zmb_monkey_bomb_world", "Monkey Bomb" );
        else if ( c == 9 ) self apply_model( "t6_wpn_zmb_shield_world", "Riot Shield" );
        else if ( c == 10 ) self apply_model( "c_zom_zombie1_body01", "Zombie" );
        return;
    }

    if ( p == 12 )
    {
        if ( c == 0 ) self drop_powerup( "full_ammo", "Max Ammo" );
        else if ( c == 1 ) self drop_powerup( "insta_kill", "Insta-Kill" );
        else if ( c == 2 ) self drop_powerup( "double_points", "Double Points" );
        else if ( c == 3 ) self drop_powerup( "nuke", "Nuke" );
        else if ( c == 4 ) self drop_powerup( "carpenter", "Carpenter" );
        else if ( c == 5 ) self drop_powerup( "fire_sale", "Fire Sale" );
        else if ( c == 6 )
        {
            self airx_drop_all_powerups();
        }
        return;
    }

    if ( p == 13 )
    {
        if ( c == 0 ) self spawn_prop( "zombie_teddybear", "Teddy Bear" );
        else if ( c == 1 ) self spawn_prop( "zombie_bomb", "Nuke Prop" );
        else if ( c == 2 ) self spawn_prop( "t6_wpn_zmb_raygun_world", "Ray Gun Prop" );
        else if ( c == 3 ) self spawn_prop( "t6_wpn_zmb_monkey_bomb_world", "Monkey Prop" );
        else if ( c == 4 ) self spawn_sky_platform();
        else if ( c == 5 ) self explode_crosshair();
        else if ( c == 6 ) self delete_all_props();
        else if ( c == 7 ) self teleport_skybase();
        else if ( c == 8 ) self delete_skybase();
        return;
    }

    if ( p == 14 )
    {
        if ( c == 0 ) self kill_all_zombies();
        else if ( c == 1 ) { self toggle_freeze_zombies(); self menu_load_page( 14, 1 ); }
        else if ( c == 2 ) self tp_zombies_crosshair();
        else if ( c == 3 ) self tp_zombies_me();
        else if ( c == 4 ) self oneshot_zombies();
        else if ( c == 5 ) self skip_rounds( 1 );
        else if ( c == 6 ) self skip_rounds( 5 );
        else if ( c == 7 ) self skip_rounds( 10 );
        else if ( c == 8 ) self show_zombie_count();
        return;
    }

    if ( p == 15 )
    {
        t = self troll_target();
        if ( c == 0 ) self toggle_chat_spam();
        else if ( c == 1 ) self toggle_freeze( t );
        else if ( c == 2 ) self troll_space( t );
        else if ( c == 3 ) self toggle_spin( t );
        else if ( c == 4 ) self troll_flash( t );
        else if ( c == 5 ) self troll_take_weapons( t );
        else if ( c == 6 ) { t setvelocity( ( 0, 0, 1200 ) ); self menu_message( "^6Launched: " + t.name ); }
        else if ( c == 7 ) { t setblur( 8, 0.5 ); self menu_message( "^6Blurred: " + t.name ); }
        self menu_load_page( 15, 1 );
        return;
    }

    if ( p == 16 )
    {
        if ( c == 0 )
        {
            setdvar( "party_connectToOthers", "0" );
            setdvar( "partyMigrate_disabled", "1" );
            setdvar( "party_mergingEnabled", "0" );
            self menu_message( "^6Force Host Enabled" );
        }
        else if ( c == 1 ) self menu_message( "^6Origin: " + self.origin );
        else if ( c == 2 ) self menu_message( "^6Angles: " + self getplayerangles() );
        else if ( c == 3 ) self menu_message( "^6Overflow Strings: " + level.airx_str_count + "/50" );
        else if ( c == 4 ) { airx_overflow_clear(); self menu_message( "^6Overflow Cleaned" ); }
        else if ( c == 5 )
        {
            self.mod_hud_hidden = !self.mod_hud_hidden;
            if ( self.mod_hud_hidden ) self setclientuivisibilityflag( "hud_visible", 0 );
            else self setclientuivisibilityflag( "hud_visible", 1 );
            self menu_load_page( 16, 1 );
        }
        else if ( c == 6 ) self all_clients_access( 0 );
        else if ( c == 7 ) map_restart( 0 );
        return;
    }

    if ( p == 17 )
    {
        if ( c <= 4 )
        {
            self.menu_theme = c;
            self menu_apply_theme();
            self menu_message( "^6Theme Applied" );
        }
        else if ( c == 5 )
        {
            self menu_close_ui();
        }
        else if ( c == 6 )
        {
            if ( isdefined( self.menu_debug ) && self.menu_debug )
                self.menu_debug = 0;
            else
                self.menu_debug = 1;
            self menu_load_page( 17, 1 );
        }
        return;
    }

    if ( p == 18 )
    {
        if ( isdefined( level.players ) && c < level.players.size )
        {
            self.menu_target = c;
            self.airx_selected_player = level.players[c];
            self menu_load_page( 20 );
        }
        return;
    }

    if ( p == 19 )
    {
        if ( c == 0 ) self all_clients_access( 1 );
        else if ( c == 1 ) self all_clients_access( 2 );
        else if ( c == 2 ) self all_clients_access( 0 );
        else if ( c == 3 ) self all_clients_god();
        else if ( c == 4 ) self all_clients_points();
        else if ( c == 5 ) self all_clients_perks();
        else if ( c == 6 ) self all_clients_revive();
        else if ( c == 7 ) self all_clients_tp_me();
        else if ( c == 8 ) self all_clients_freeze( 1 );
        else if ( c == 9 ) self all_clients_freeze( 0 );
        else if ( c == 10 ) self all_clients_space();
        else if ( c == 11 ) self all_clients_take_weapons();
        else if ( c == 12 ) self all_clients_flash();
        return;
    }

    if ( p == 20 )
    {
        t = self.airx_selected_player;
        if ( !isdefined( t ) )
        {
            self menu_message( "^1Player disconnected" );
            self menu_load_page( 18 );
            return;
        }
        if ( c == 0 ) self set_player_access( t, 1, "Verified" );
        else if ( c == 1 ) self set_player_access( t, 2, "VIP" );
        else if ( c == 2 ) self set_player_access( t, 3, "Admin" );
        else if ( c == 3 ) self set_player_access( t, 0, "None" );
        else if ( c == 4 ) self toggle_god( t );
        else if ( c == 5 ) { self airx_points( t, 10000 ); self menu_message( "^6+10k -> " + t.name ); }
        else if ( c == 6 ) self give_all_perks( t );
        else if ( c == 7 ) self airx_revive( t );
        else if ( c == 8 ) { t setorigin( self.origin ); self menu_message( "^6TP -> Me: " + t.name ); }
        else if ( c == 9 ) { self setorigin( t.origin ); self menu_message( "^6TP -> " + t.name ); }
        else if ( c == 10 ) self toggle_freeze( t );
        else if ( c == 11 ) self troll_space( t );
        else if ( c == 12 ) self toggle_spin( t );
        else if ( c == 13 ) self troll_flash( t );
        else if ( c == 14 ) self troll_take_weapons( t );
        else if ( c == 15 ) { t suicide(); self menu_message( "^1Killed: " + t.name ); }
        else if ( c == 16 )
        {
            if ( self menu_is_host() && t != self )
            {
                kick( t.clientid );
                self menu_message( "^1Kicked: " + t.name );
            }
            else
            {
                self menu_message( "^1Cannot kick host/self" );
            }
        }
        self menu_load_page( 20, 1 );
    }
}

set_player_access( t, lvl, label )
{
    if ( t menu_is_host() )
    {
        self menu_message( "^1Cannot change Host access" );
        return;
    }
    prev = 0;
    if ( isdefined( t.menu_access ) ) prev = t.menu_access;
    t.menu_access = lvl;
    if ( lvl >= 1 )
    {
        t iprintlnbold( "^6Jiggy Menu v1.0 ^7(" + label + ") - L2 + R3 to open" );
        if ( prev < 1 )
            t thread welcome_message();
    }
    else
    {
        if ( isdefined( t.menu_open ) && t.menu_open )
        {
            t thread menu_close_ui();
        }
        t iprintln( "^1Menu Access Removed" );
    }
    self menu_message( "^6" + t.name + " -> " + label );
}

all_clients_access( lvl )
{
    if ( !isdefined( level.players ) ) return;
    for ( i = 0; i < level.players.size; i++ )
    {
        p = level.players[i];
        if ( !p menu_is_host() )
        {
            prev = 0;
            if ( isdefined( p.menu_access ) ) prev = p.menu_access;
            p.menu_access = lvl;
            if ( lvl >= 1 )
            {
                p iprintlnbold( "^6Jiggy Menu v1.0 Granted ^7- L2 + R3 to open" );
                if ( prev < 1 )
                    p thread welcome_message();
            }
            else if ( isdefined( p.menu_open ) && p.menu_open ) p thread menu_close_ui();
        }
    }
    self menu_message( "^6Updated All Clients Access" );
}

all_clients_god()
{
    if ( !isdefined( level.players ) ) return;
    for ( i = 0; i < level.players.size; i++ )
    {
        p = level.players[i];
        p.mod_god = 1;
        p enableinvulnerability();
    }
    self menu_message( "^6God Mode -> All" );
}

all_clients_points()
{
    if ( !isdefined( level.players ) ) return;
    for ( i = 0; i < level.players.size; i++ )
    {
        self airx_points( level.players[i], 10000 );
    }
    self menu_message( "^6+10,000 Points -> All" );
}

all_clients_perks()
{
    self all_clients_perk_queue();
    self menu_message( "^6Map perks queued for all players" );
}

airx_revive( t )
{
    if ( !isdefined( t ) || !isalive( self ) ) return;
    down = 0;
    if ( isdefined( t.revivetrigger ) ) down = 1;
    if ( isdefined( t.laststand ) && t.laststand ) down = 1;
    if ( !down )
    {
        self menu_message( "^1Player is not down" );
        return;
    }
    if ( !isdefined( level.isresetting_grief ) || !level.isresetting_grief )
    {
        if ( !isdefined( self.revives ) )
            self.revives = 0;
    }
    if ( isdefined( t.revivetrigger ) && !isdefined( t.revivetrigger.beingrevived ) )
    {
        self menu_message( "^1Revive not ready yet" );
        return;
    }
    t thread maps\mp\zombies\_zm_laststand::auto_revive( self );
    self menu_message( "^6Reviving: " + t.name );
}

all_clients_revive()
{
    if ( !isdefined( level.players ) ) return;
    for ( i = 0; i < level.players.size; i++ )
    {
        t = level.players[i];
        if ( !isdefined( t ) ) continue;
        if ( isdefined( t.revivetrigger ) || ( isdefined( t.laststand ) && t.laststand ) )
            self airx_revive( t );
    }
    self menu_message( "^6Revive requested for downed players" );
}

airx_points( t, amount )
{
    if ( !isdefined( t ) ) return;
    if ( !isdefined( level.intermission ) || level.intermission ) return;
    if ( !isdefined( t.score ) || !isdefined( t.pers ) || !isdefined( t.score_total ) )
    {
        self menu_message( "^1Player score is not ready" );
        return;
    }
    t maps\mp\zombies\_zm_score::add_to_player_score( amount );
}

all_clients_tp_me()
{
    if ( !isdefined( level.players ) ) return;
    for ( i = 0; i < level.players.size; i++ )
    {
        if ( level.players[i] != self )
        {
            level.players[i] setorigin( self.origin );
        }
    }
    self menu_message( "^6Teleported All To Me" );
}

all_clients_freeze( st )
{
    if ( !isdefined( level.players ) ) return;
    for ( i = 0; i < level.players.size; i++ )
    {
        p = level.players[i];
        if ( p != self )
        {
            p.troll_frozen = st;
            p freezecontrols( st );
        }
    }
    if ( st ) self menu_message( "^6Froze All" );
    else self menu_message( "^6Unfroze All" );
}

all_clients_space()
{
    if ( !isdefined( level.players ) ) return;
    for ( i = 0; i < level.players.size; i++ )
    {
        p = level.players[i];
        if ( p != self ) airx_send_space( p );
    }
    self menu_message( "^6Sent All To Space" );
}

all_clients_take_weapons()
{
    if ( !isdefined( level.players ) ) return;
    for ( i = 0; i < level.players.size; i++ )
    {
        if ( level.players[i] != self ) level.players[i] takeallweapons();
    }
    self menu_message( "^6Took All Weapons" );
}

all_clients_flash()
{
    if ( !isdefined( level.players ) ) return;
    for ( i = 0; i < level.players.size; i++ )
    {
        if ( level.players[i] != self ) level.players[i] shellshock( "flash_grenade_mp", 3 );
    }
    self menu_message( "^6Flashed All" );
}

broadcast_bold( msg )
{
    if ( !isdefined( level.players ) ) return;
    for ( i = 0; i < level.players.size; i++ )
    {
        level.players[i] iprintlnbold( msg );
    }
}

menu_say_visible( msg )
{
    self broadcast_bold( msg );
    self sayall( msg );
}

troll_target()
{
    if ( isdefined( self.menu_page ) && self.menu_page == 20 && isdefined( self.airx_selected_player ) )
        return self.airx_selected_player;
    if ( isdefined( level.players ) && level.players.size > 0 && self.menu_target < level.players.size )
    {
        return level.players[self.menu_target];
    }
    return self;
}

get_chat_spam_message()
{
    if ( isdefined( self.last_say_msg ) && self.last_say_msg != "" )
        return self.last_say_msg;
    return "Jiggy Menu v1.0";
}

toggle_chat_spam()
{
    self.troll_spam = !self.troll_spam;
    if ( self.troll_spam )
    {
        self menu_message( "Spamming: " + self get_chat_spam_message() );
        self thread chat_spam_loop();
    }
    else self notify( "stop_chat_spam" );
}

chat_spam_loop()
{
    self endon( "disconnect" );
    self endon( "stop_chat_spam" );
    for ( ;; )
    {
        self menu_say_visible( self get_chat_spam_message() );
        wait 2;
    }
}

toggle_freeze( t )
{
    if ( !isdefined( t.troll_frozen ) ) t.troll_frozen = 0;
    t.troll_frozen = !t.troll_frozen;
    t freezecontrols( t.troll_frozen );
}

troll_space( t )
{
    airx_send_space( t );
    self menu_message( "^6Sent to space: " + t.name );
}

toggle_spin( t )
{
    if ( !isdefined( t.troll_spin ) ) t.troll_spin = 0;
    t.troll_spin = !t.troll_spin;
    if ( t.troll_spin ) t thread spin_loop();
    else t notify( "stop_spin" );
}

spin_loop()
{
    self endon( "disconnect" );
    self endon( "stop_spin" );
    for ( ;; )
    {
        a = self getplayerangles();
        self setplayerangles( ( a[0], a[1] + 25, a[2] ) );
        wait 0.05;
    }
}

troll_flash( t )
{
    t shellshock( "flash_grenade_mp", 3 );
    self menu_message( "^6Flashed: " + t.name );
}

troll_take_weapons( t )
{
    t takeallweapons();
    self menu_message( "^6Took weapons: " + t.name );
}

toggle_god( target )
{
    if ( !isdefined( target.mod_god ) ) target.mod_god = 0;
    target.mod_god = !target.mod_god;
    if ( target.mod_god ) target enableinvulnerability();
    else target disableinvulnerability();
}

toggle_ammo()
{
    self.mod_ammo = !self.mod_ammo;
    if ( self.mod_ammo ) self thread ammo_loop();
    else self notify( "stop_inf_ammo" );
}

ammo_loop()
{
    self endon( "disconnect" );
    self endon( "stop_inf_ammo" );
    for ( ;; )
    {
        w = self menu_current_weapon();
        if ( isdefined( w ) && w != "none" )
        {
            self setweaponammoclip( w, weaponclipsize( w ) );
            self givemaxammo( w );
        }
        wait 0.1;
    }
}

give_cur_max_ammo()
{
    w = self menu_current_weapon();
    if ( isdefined( w ) && w != "none" )
    {
        self setweaponammoclip( w, weaponclipsize( w ) );
        self givemaxammo( w );
        self menu_message( "^6Max Ammo Given" );
    }
}

toggle_ufo()
{
    self.mod_ufo = !self.mod_ufo;
    if ( self.mod_ufo )
    {
        self airx_barrier_flight_start();
        self thread ufo_loop();
        self menu_message( "^6Noclip ON ^7(R2/Sprint: Fly | L2: Back | X: Up | O: Down)" );
    }
    else
    {
        self notify( "stop_ufo" );
        self unlink();
        if ( isdefined( self.ufo_ent ) )
        {
            self.ufo_ent delete();
            self.ufo_ent = undefined;
        }
        if ( isdefined( self.menu_open ) && self.menu_open )
            self disableweapons();
        else
        {
            self enableweapons();
            self menu_apply_pending_weapon();
        }
    }
}

ufo_forward( ang )
{
    pitch = ang[0];
    yaw = ang[1];
    return ( cos( pitch ) * cos( yaw ), cos( pitch ) * sin( yaw ), -1 * sin( pitch ) );
}

ufo_loop()
{
    self endon( "disconnect" );
    self endon( "stop_ufo" );
    self.ufo_ent = spawn( "script_origin", self.origin );
    self playerlinkto( self.ufo_ent );
    self.airx_noclip_floor = self.origin[2];
    self.airx_height_notified = 0;
    self.menu_last_weapon = self menu_current_weapon();
    self disableweapons();
    speed = 30;
    for ( ;; )
    {
        fwd = self ufo_forward( self getplayerangles() );
        if ( self attackbuttonpressed() || self sprintbuttonpressed() )
        {
            self.ufo_ent.origin = self.ufo_ent.origin + ( fwd * speed );
        }
        else if ( self adsbuttonpressed() )
        {
            self.ufo_ent.origin = self.ufo_ent.origin - ( fwd * speed );
        }
        if ( !self.menu_open )
        {
            if ( self jumpbuttonpressed() )
            {
                self.ufo_ent.origin = self.ufo_ent.origin + ( 0, 0, speed );
            }
            else if ( self stancebuttonpressed() )
            {
                self.ufo_ent.origin = self.ufo_ent.origin - ( 0, 0, speed );
            }
        }
        self airx_height_enforce();
        wait 0.05;
    }
}

toggle_speed()
{
    self.mod_speed = !self.mod_speed;
    if ( self.mod_speed ) self setmovespeedscale( 2.0 );
    else self setmovespeedscale( 1.0 );
}

toggle_invis()
{
    self.mod_invis = !self.mod_invis;
    if ( self.mod_invis ) self hide();
    else self show();
}

toggle_3rd()
{
    self.mod_3rd = !self.mod_3rd;
    self setclientthirdperson( self.mod_3rd );
}

toggle_mjump()
{
    self.mod_mjump = !self.mod_mjump;
    if ( self.mod_mjump )
    {
        self thread mjump_loop();
        self airx_height_monitor_start();
    }
    else self notify( "stop_mjump" );
}

mjump_loop()
{
    self endon( "disconnect" );
    self endon( "stop_mjump" );
    for ( ;; )
    {
        if ( !self.menu_open && self jumpbuttonpressed() )
        {
            v = self getvelocity();
            if ( self.origin[2] >= self airx_height_cap() - 20 )
            {
                self airx_height_enforce();
                self setvelocity( ( v[0], v[1], 0 ) );
                self airx_height_notify();
            }
            else
                self setvelocity( ( v[0], v[1], 360 ) );
            wait 0.25;
        }
        wait 0.05;
    }
}

toggle_jetpack()
{
    self.mod_jetpack = !self.mod_jetpack;
    if ( self.mod_jetpack )
    {
        self airx_barrier_flight_start();
        self thread jetpack_loop();
        self airx_height_monitor_start();
    }
    else self notify( "stop_jetpack" );
}

jetpack_loop()
{
    self endon( "disconnect" );
    self endon( "stop_jetpack" );
    for ( ;; )
    {
        if ( !self.menu_open && self jumpbuttonpressed() )
        {
            v = self getvelocity();
            cap = self airx_height_cap();
            if ( self.origin[2] >= cap - 20 )
            {
                self airx_height_notify();
                self setvelocity( ( v[0], v[1], 0 ) );
                self airx_height_enforce();
                if ( isdefined( self.mod_ufo ) && !self.mod_ufo )
                    self setorigin( ( self.origin[0], self.origin[1], cap ) );
            }
            else
            {
                rise = 290;
                remaining = ( cap - self.origin[2] ) / 0.08;
                if ( remaining < rise ) rise = remaining;
                self setvelocity( ( v[0], v[1], rise ) );
                airx_fx( 1, self.origin );
            }
        }
        wait 0.08;
    }
}

airx_height_cap()
{
    if ( !isdefined( level.airx_height_base ) )
        level.airx_height_base = self.origin[2];
    return level.airx_height_base + 2000;
}

airx_height_floor()
{
    if ( !isdefined( level.airx_height_base ) )
        level.airx_height_base = self.origin[2];
    floor_z = level.airx_height_base - 1200;
    if ( isdefined( self.airx_noclip_floor ) && self.airx_noclip_floor < floor_z )
        floor_z = self.airx_noclip_floor;
    return floor_z;
}

airx_height_notify()
{
    if ( !isdefined( self.airx_height_notified ) || !self.airx_height_notified )
    {
        self.airx_height_notified = 1;
        self iprintln( "^6Height limit reached" );
    }
}

airx_height_monitor_start()
{
    self airx_height_cap();
    if ( isdefined( self.airx_height_monitor ) && self.airx_height_monitor )
        return;
    self.airx_height_monitor = 1;
    self thread airx_height_monitor();
}

airx_height_monitor()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        jetpack = isdefined( self.mod_jetpack ) && self.mod_jetpack;
        mjump = isdefined( self.mod_mjump ) && self.mod_mjump;
        if ( !jetpack && !mjump )
        {
            self.airx_height_monitor = 0;
            if ( !isdefined( self.mod_ufo ) || !self.mod_ufo )
                self.airx_height_notified = 0;
            return;
        }
        if ( isalive( self ) )
            self airx_height_enforce();
        wait 0.05;
    }
}

airx_height_enforce()
{
    cap = self airx_height_cap();
    pos = self.origin;
    noclip = isdefined( self.mod_ufo ) && self.mod_ufo;
    if ( noclip && isdefined( self.ufo_ent ) )
        pos = self.ufo_ent.origin;

    clamped = pos[2];
    if ( pos[2] >= cap )
    {
        clamped = cap;
        self airx_height_notify();
    }
    else if ( noclip && pos[2] < self airx_height_floor() )
        clamped = self airx_height_floor();

    if ( clamped != pos[2] )
    {
        if ( noclip && isdefined( self.ufo_ent ) )
            self.ufo_ent.origin = ( pos[0], pos[1], clamped );
        else
            self setorigin( ( pos[0], pos[1], clamped ) );
    }
    if ( !noclip && pos[2] >= cap )
    {
        v = self getvelocity();
        if ( v[2] > 0 )
            self setvelocity( ( v[0], v[1], 0 ) );
    }
    if ( pos[2] < cap - 100 )
        self.airx_height_notified = 0;
}

airx_send_space( t )
{
    pos = t.origin;
    if ( isdefined( t.mod_ufo ) && t.mod_ufo && isdefined( t.ufo_ent ) )
        pos = t.ufo_ent.origin;
    cap = t airx_height_cap();
    z = pos[2] + 3000;
    if ( z > cap )
    {
        z = cap;
        t airx_height_notify();
    }
    if ( z < pos[2] )
        z = pos[2];
    if ( isdefined( t.mod_ufo ) && t.mod_ufo && isdefined( t.ufo_ent ) )
        t.ufo_ent.origin = ( pos[0], pos[1], z );
    else
        t setorigin( ( pos[0], pos[1], z ) );
}

toggle_phd()
{
    self.mod_phd = !self.mod_phd;
    if ( self.mod_phd ) self thread phd_loop();
    else self notify( "stop_phd" );
}

phd_loop()
{
    self endon( "disconnect" );
    self endon( "stop_phd" );
    for ( ;; )
    {
        if ( !self.menu_open && self stancebuttonpressed() )
        {
            airx_fx( 6, self.origin );
            radiusdamage( self.origin, 220, 5000, 1000, self );
            earthquake( 0.4, 1, self.origin, 400 );
            wait 1.2;
        }
        wait 0.05;
    }
}

toggle_cherry()
{
    self.mod_cherry = !self.mod_cherry;
    if ( self.mod_cherry ) self thread cherry_loop();
    else self notify( "stop_cherry" );
}

cherry_loop()
{
    self endon( "disconnect" );
    self endon( "stop_cherry" );
    for ( ;; )
    {
        self waittill( "reload_start" );
        airx_fx( 2, self.origin + ( 0, 0, 32 ) );
        z = getaiarray( "axis" );
        for ( i = 0; i < z.size; i++ )
        {
            if ( distance( self.origin, z[i].origin ) < 180 )
            {
                z[i] dodamage( 5000, self.origin, self );
            }
        }
    }
}

toggle_rapid()
{
    self.mod_rapid = !self.mod_rapid;
    if ( self.mod_rapid )
    {
        self.airx_rapid_owned = [];
        perks = [];
        perks[0] = "specialty_rof";
        perks[1] = "specialty_fastreload";
        self airx_queue_perks( self, perks, 1 );
    }
    else
    {
        if ( isdefined( self.airx_rapid_owned ) )
        {
            for ( i = 0; i < self.airx_rapid_owned.size; i++ )
            {
                perk = self.airx_rapid_owned[i];
                if ( airx_has_active_perk( self, perk ) )
                    self notify( perk + "_stop" );
            }
        }
        self.airx_rapid_owned = [];
    }
}

toggle_dropshot()
{
    self.mod_drop = !self.mod_drop;
    if ( self.mod_drop ) self thread dropshot_loop();
    else self notify( "stop_dropshot" );
}

dropshot_loop()
{
    self endon( "disconnect" );
    self endon( "stop_dropshot" );
    for ( ;; )
    {
        if ( !self.menu_open && self attackbuttonpressed() )
        {
            self setstance( "prone" );
            wait 0.3;
        }
        wait 0.05;
    }
}

do_quick_mods()
{
    if ( !self.mod_god ) self toggle_god( self );
    if ( !self.mod_ammo ) self toggle_ammo();
    if ( !self.mod_speed ) self toggle_speed();
    self give_all_perks( self );
    self menu_message( "^6Quick Mods Enabled!" );
}

trace_crosshair()
{
    eye = self geteye();
    fwd = self ufo_forward( self getplayerangles() );
    end = eye + ( fwd * 8000 );
    tr = bullettrace( eye, end, 0, self );
    return tr["position"];
}

teleport_crosshair()
{
    pos = self trace_crosshair();
    if ( !isdefined( pos ) )
    {
        self menu_message( "^1Target not available on this map" );
        return;
    }
    self setorigin( pos + ( 0, 0, 12 ) );
    self menu_message( "^6Teleported" );
}

airx_flag( v )
{
    return isdefined( v ) && v;
}

airx_player_ready( t )
{
    if ( !isdefined( t ) || !isalive( t ) ) return 0;
    if ( isdefined( t.laststand ) && t.laststand ) return 0;
    if ( isdefined( t.revivetrigger ) ) return 0;
    if ( isdefined( level.intermission ) && level.intermission ) return 0;
    return 1;
}

airx_perk_available( perk )
{
    if ( !isdefined( perk ) || !isdefined( level._custom_perks ) ) return 0;
    if ( !isdefined( level.createfx_enabled ) || level.createfx_enabled ) return 0;
    if ( perk == "specialty_armorvest" )
    {
        if ( !airx_flag( level.zombiemode_using_juggernaut_perk ) ) return 0;
        if ( !isdefined( level.zombie_vars ) || !isdefined( level.zombie_vars["zombie_perk_juggernaut_health"] ) ) return 0;
        return 1;
    }
    if ( perk == "specialty_quickrevive" ) return airx_flag( level.zombiemode_using_revive_perk );
    if ( perk == "specialty_fastreload" ) return airx_flag( level.zombiemode_using_sleightofhand_perk );
    if ( perk == "specialty_rof" ) return airx_flag( level.zombiemode_using_doubletap_perk );
    if ( perk == "specialty_longersprint" ) return airx_flag( level.zombiemode_using_marathon_perk );
    if ( perk == "specialty_additionalprimaryweapon" ) return airx_flag( level.zombiemode_using_additionalprimaryweapon_perk );
    if ( perk == "specialty_deadshot" ) return airx_flag( level.zombiemode_using_deadshot_perk );
    if ( perk == "specialty_scavenger" ) return airx_flag( level.zombiemode_using_tombstone_perk );
    return 0;
}

airx_has_active_perk( t, perk )
{
    if ( isdefined( t.perks_active ) )
    {
        for ( i = 0; i < t.perks_active.size; i++ )
        {
            if ( isdefined( t.perks_active[i] ) && t.perks_active[i] == perk )
                return 1;
        }
    }
    return 0;
}

airx_perk_owned( t, perk )
{
    if ( t hasperk( perk ) ) return 1;
    if ( isdefined( t.disabled_perks ) && isdefined( t.disabled_perks[perk] ) && t.disabled_perks[perk] ) return 1;
    if ( isdefined( t.perks_active ) )
    {
        for ( i = 0; i < t.perks_active.size; i++ )
        {
            a = t.perks_active[i];
            if ( isdefined( a ) && ( a == perk || a == perk + "_upgrade" ) )
                return 1;
        }
    }
    return 0;
}

airx_cancel_perks( t )
{
    n = level.airx_pq_perks.size;
    players = [];
    perks = [];
    owners = [];
    rapid = [];
    for ( i = 0; i < n; i++ )
    {
        p = level.airx_pq_players[i];
        if ( !isdefined( p ) ) continue;
        if ( isdefined( t ) && p == t ) continue;
        k = perks.size;
        players[k] = p;
        perks[k] = level.airx_pq_perks[i];
        owners[k] = level.airx_pq_owners[i];
        rapid[k] = level.airx_pq_rapid[i];
    }
    level.airx_pq_players = players;
    level.airx_pq_perks = perks;
    level.airx_pq_owners = owners;
    level.airx_pq_rapid = rapid;
}

airx_watch_perk_cancel( event )
{
    self endon( "disconnect" );
    for ( ;; )
    {
        self waittill( event );
        airx_cancel_perks( self );
    }
}

airx_queue_perks( t, perks, rapid )
{
    if ( !airx_player_ready( t ) )
    {
        self menu_message( "^1Perks unavailable: player is down or not spawned" );
        return;
    }
    if ( !isdefined( t.airx_perk_watch ) )
    {
        t.airx_perk_watch = 1;
        t thread airx_watch_perk_cancel( "death" );
        t thread airx_watch_perk_cancel( "player_downed" );
    }
    added = 0;
    for ( i = 0; i < perks.size; i++ )
    {
        perk = perks[i];
        if ( !airx_perk_available( perk ) ) continue;
        if ( airx_perk_owned( t, perk ) ) continue;
        duplicate = 0;
        for ( j = 0; j < level.airx_pq_perks.size; j++ )
        {
            p = level.airx_pq_players[j];
            if ( isdefined( p ) && p == t && level.airx_pq_perks[j] == perk )
                duplicate = 1;
        }
        if ( duplicate ) continue;
        if ( level.airx_pq_perks.size >= 64 ) break;
        k = level.airx_pq_perks.size;
        level.airx_pq_players[k] = t;
        level.airx_pq_perks[k] = perk;
        level.airx_pq_owners[k] = self;
        level.airx_pq_rapid[k] = rapid;
        added++;
    }
    if ( added > 0 && !level.airx_pq_worker )
    {
        level.airx_pq_worker = 1;
        level thread airx_perk_worker();
    }
}

airx_perk_worker()
{
    level endon( "end_game" );
    while ( level.airx_pq_perks.size > 0 )
    {
        t = level.airx_pq_players[0];
        perk = level.airx_pq_perks[0];
        rapid = level.airx_pq_rapid[0];

        players = [];
        perks = [];
        owners = [];
        modes = [];
        for ( i = 1; i < level.airx_pq_perks.size; i++ )
        {
            k = i - 1;
            players[k] = level.airx_pq_players[i];
            perks[k] = level.airx_pq_perks[i];
            owners[k] = level.airx_pq_owners[i];
            modes[k] = level.airx_pq_rapid[i];
        }
        level.airx_pq_players = players;
        level.airx_pq_perks = perks;
        level.airx_pq_owners = owners;
        level.airx_pq_rapid = modes;

        if ( !airx_player_ready( t ) ) continue;
        if ( isdefined( t.perk_purchased ) )
        {
            // Let a normal perk purchase finish before granting more.
            waited = 0;
            while ( isdefined( t ) && isdefined( t.perk_purchased ) && waited < 40 )
            {
                wait 0.1;
                waited++;
            }
            if ( !isdefined( t ) ) continue;
            if ( isdefined( t.perk_purchased ) ) continue;
        }
        if ( !airx_player_ready( t ) ) continue;
        if ( !airx_perk_available( perk ) ) continue;
        if ( airx_perk_owned( t, perk ) ) continue;
        if ( rapid && ( !isdefined( t.mod_rapid ) || !t.mod_rapid ) ) continue;

        if ( !isdefined( t.num_perks ) ) t.num_perks = 0;
        t maps\mp\zombies\_zm_perks::give_perk( perk, 0 );
        if ( rapid && isdefined( t ) )
        {
            if ( !isdefined( t.airx_rapid_owned ) ) t.airx_rapid_owned = [];
            t.airx_rapid_owned[t.airx_rapid_owned.size] = perk;
        }
        wait 0.5;
    }
    level.airx_pq_worker = 0;
}

give_one_perk( target, perk, label )
{
    if ( !isdefined( target ) ) return;
    if ( !airx_perk_available( perk ) )
    {
        self menu_message( "^1" + label + " not available on this map" );
        return;
    }
    if ( airx_perk_owned( target, perk ) )
    {
        self menu_message( "^6Already have: " + label );
        return;
    }
    perks = [];
    perks[0] = perk;
    self airx_queue_perks( target, perks, 0 );
}

give_all_perks( target )
{
    if ( !isdefined( target ) ) return;
    perks = [];
    perks[0] = "specialty_armorvest";
    perks[1] = "specialty_quickrevive";
    perks[2] = "specialty_fastreload";
    perks[3] = "specialty_rof";
    perks[4] = "specialty_longersprint";
    perks[5] = "specialty_additionalprimaryweapon";
    perks[6] = "specialty_deadshot";
    perks[7] = "specialty_scavenger";
    self airx_queue_perks( target, perks, 0 );
}

airx_clear_perks()
{
    airx_cancel_perks( self );
    if ( isdefined( self.perks_active ) )
    {
        for ( i = 0; i < self.perks_active.size; i++ )
        {
            perk = self.perks_active[i];
            if ( isdefined( perk ) && airx_perk_available( perk ) )
                self notify( perk + "_stop" );
        }
        self menu_message( "^1Perks Cleared" );
        return;
    }
    self menu_message( "^1No tracked perks to clear" );
}

all_clients_perk_queue()
{
    if ( !isdefined( level.players ) ) return;
    for ( i = 0; i < level.players.size; i++ )
    {
        t = level.players[i];
        if ( airx_player_ready( t ) )
            self give_all_perks( t );
    }
}

set_player_fx( mode )
{
    if ( mode != 0 && self.mod_fx != mode && !isdefined( airx_get_fx( mode ) ) )
    {
        self menu_message( "^1Effect not available on this map" );
        return;
    }
    self notify( "stop_player_fx" );
    if ( self.mod_fx == mode || mode == 0 )
    {
        self.mod_fx = 0;
        return;
    }
    self.mod_fx = mode;
    self thread player_fx_loop( mode );
}

player_fx_loop( mode )
{
    self endon( "disconnect" );
    self endon( "stop_player_fx" );
    for ( ;; )
    {
        if ( mode == 1 ) airx_fx( 1, self.origin + ( 0, 0, 24 ) );
        else if ( mode == 2 ) airx_fx( 2, self.origin + ( 0, 0, 28 ) );
        else if ( mode == 3 ) airx_fx( 3, self.origin + ( 0, 0, 32 ) );
        else if ( mode == 4 ) airx_fx( 4, self.origin + ( 0, 0, 16 ) );
        else if ( mode == 5 ) airx_fx( 5, self.origin + ( 0, 0, 16 ) );
        else if ( mode == 6 ) airx_fx( 6, self.origin );
        wait 0.25;
    }
}

toggle_aim_ads()
{
    self.mod_aim_ads = !self.mod_aim_ads;
    if ( self.mod_aim_ads ) self thread aim_ads_loop();
    else self notify( "stop_aim_ads" );
}

aim_ads_loop()
{
    self endon( "disconnect" );
    self endon( "stop_aim_ads" );
    for ( ;; )
    {
        if ( !self.menu_open && self adsbuttonpressed() )
        {
            best = self closest_zombie();
            if ( isdefined( best ) )
            {
                dir = ( best.origin + ( 0, 0, 48 ) ) - self geteye();
                self setplayerangles( vectortoangles( dir ) );
            }
        }
        wait 0.05;
    }
}

toggle_aim_unfair()
{
    self.mod_aim_unfair = !self.mod_aim_unfair;
    if ( self.mod_aim_unfair ) self thread aim_unfair_loop();
    else self notify( "stop_aim_unfair" );
}

aim_unfair_loop()
{
    self endon( "disconnect" );
    self endon( "stop_aim_unfair" );
    for ( ;; )
    {
        self waittill( "weapon_fired" );
        best = self closest_zombie();
        if ( isdefined( best ) )
        {
            best dodamage( best.health + 9999, self.origin, self );
        }
    }
}

toggle_aim_auto()
{
    self.mod_aim_auto = !self.mod_aim_auto;
    if ( self.mod_aim_auto ) self thread aim_auto_loop();
    else self notify( "stop_aim_auto" );
}

aim_auto_loop()
{
    self endon( "disconnect" );
    self endon( "stop_aim_auto" );
    for ( ;; )
    {
        z = getaiarray( "axis" );
        for ( i = 0; i < z.size; i++ )
        {
            if ( isalive( z[i] ) && distance( self.origin, z[i].origin ) < 260 )
            {
                z[i] dodamage( z[i].health + 9999, self.origin, self );
            }
        }
        wait 0.25;
    }
}

stop_all_aimbots()
{
    self.mod_aim_ads = 0;
    self.mod_aim_unfair = 0;
    self.mod_aim_auto = 0;
    self notify( "stop_aim_ads" );
    self notify( "stop_aim_unfair" );
    self notify( "stop_aim_auto" );
}

closest_zombie()
{
    z = getaiarray( "axis" );
    best = undefined;
    best_d = 999999;
    for ( i = 0; i < z.size; i++ )
    {
        if ( isalive( z[i] ) )
        {
            d = distance( self.origin, z[i].origin );
            if ( d < best_d )
            {
                best_d = d;
                best = z[i];
            }
        }
    }
    return best;
}

set_bullet_mode( mode )
{
    if ( self.mod_bullet != mode )
    {
        weap = undefined;
        if ( mode == 2 ) weap = "ray_gun_zm";
        if ( mode == 3 ) weap = "usrpg_zm";
        if ( isdefined( weap ) && !airx_weapon_available( weap ) )
        {
            self menu_message( "^1Bullet weapon not on this map" );
            return;
        }
    }
    self notify( "stop_bullets" );
    if ( self.mod_bullet == mode || mode == 0 )
    {
        self.mod_bullet = 0;
        return;
    }
    self.mod_bullet = mode;
    self thread bullet_loop( mode );
}

bullet_loop( mode )
{
    self endon( "disconnect" );
    self endon( "stop_bullets" );
    for ( ;; )
    {
        self waittill( "weapon_fired" );
        eye = self geteye();
        pos = self trace_crosshair();
        if ( !isdefined( pos ) )
        {
            self iprintln( "^1Target not available on this map" );
            continue;
        }
        if ( mode == 1 )
        {
            airx_fx( 6, pos );
            radiusdamage( pos, 180, 5000, 1000, self );
        }
        else if ( mode == 2 )
        {
            if ( airx_weapon_available( "ray_gun_zm" ) ) magicbullet( "ray_gun_zm", eye, pos, self );
        }
        else if ( mode == 3 )
        {
            if ( airx_weapon_available( "usrpg_zm" ) ) magicbullet( "usrpg_zm", eye, pos, self );
        }
        else if ( mode == 4 )
        {
            self setorigin( pos + ( 0, 0, 12 ) );
        }
        else if ( mode == 5 )
        {
            earthquake( 0.5, 2, pos, 800 );
        }
        else if ( mode == 6 )
        {
            airx_fx( 1, pos );
            radiusdamage( pos, 120, 2500, 500, self );
        }
    }
}

airx_powerup_available( pname )
{
    if ( !isdefined( level.zombie_powerups ) || !isdefined( level.active_powerups ) ) return 0;
    if ( !isdefined( level.zombie_powerups[pname] ) ) return 0;
    if ( !isdefined( level.zombie_powerups[pname].model_name ) || level.zombie_powerups[pname].model_name == "" ) return 0;
    return 1;
}

airx_model_available( mdl )
{
    if ( !isdefined( mdl ) || mdl == "" ) return 0;
    if ( mdl == "zombie_teddybear" )
        return isdefined( level.zombie_weapons );
    if ( isdefined( level.zombie_powerups ) )
    {
        keys = getarraykeys( level.zombie_powerups );
        for ( i = 0; i < keys.size; i++ )
        {
            pu = level.zombie_powerups[keys[i]];
            if ( isdefined( pu ) && isdefined( pu.model_name ) && pu.model_name == mdl )
                return 1;
        }
    }
    if ( mdl == "t6_wpn_zmb_raygun_world" && airx_weapon_available( "ray_gun_zm" ) )
    {
        wm = getweaponmodel( "ray_gun_zm" );
        if ( isdefined( wm ) && wm == mdl ) return 1;
    }
    if ( mdl == "t6_wpn_zmb_monkey_bomb_world" )
    {
        if ( airx_weapon_available( "cymbal_monkey_zm" ) && isdefined( level.cymbal_monkey_model ) && level.cymbal_monkey_model == mdl )
            return 1;
    }
    if ( mdl == "t6_wpn_zmb_shield_world" )
    {
        if ( isdefined( level.carriedshieldmodel ) && isdefined( level.carriedshieldmodel[0] ) && level.carriedshieldmodel[0] == mdl )
            return 1;
    }
    if ( mdl == "c_zom_zombie1_body01" )
    {
        if ( isdefined( level.airx_seen_zombie_model ) ) return 1;
        z = getaiarray( "axis" );
        for ( i = 0; i < z.size; i++ )
        {
            if ( isdefined( z[i] ) && isdefined( z[i].model ) && z[i].model == mdl )
            {
                level.airx_seen_zombie_model = 1;
                return 1;
            }
        }
        if ( isdefined( level.script ) && level.script == "zm_transit" ) return 1;
    }
    return 0;
}

apply_model( mdl, label )
{
    if ( !airx_player_ready( self ) )
    {
        self menu_message( "^1Cannot change model while down" );
        return;
    }
    if ( !airx_model_available( mdl ) )
    {
        self menu_message( "^1" + label + " not available on this map" );
        return;
    }
    if ( !isdefined( self.airx_original_model ) && isdefined( self.model ) )
        self.airx_original_model = self.model;
    self setmodel( mdl );
    self menu_message( "^6Model set - turn on 3rd Person to see it" );
}

airx_reset_model()
{
    if ( isdefined( self.airx_original_model ) )
    {
        if ( isalive( self ) ) self setmodel( self.airx_original_model );
        self.airx_original_model = undefined;
    }
    self show();
    self menu_message( "^6Model set - turn on 3rd Person to see it" );
}

drop_powerup( pname, label )
{
    if ( !airx_player_ready( self ) ) return;
    if ( !airx_powerup_available( pname ) )
    {
        self menu_message( "^1" + label + " not available on this map" );
        return;
    }
    active = 0;
    keys = getarraykeys( level.active_powerups );
    for ( i = 0; i < keys.size; i++ )
        if ( isdefined( level.active_powerups[keys[i]] ) ) active++;
    if ( active >= 10 )
    {
        self menu_message( "^1Too many active power-ups; collect some first" );
        return;
    }
    fwd = self ufo_forward( self getplayerangles() );
    // Keep the drop at ground height regardless of viewing pitch.
    yaw = self getplayerangles();
    spot = self.origin + ( cos( yaw[1] ) * 70, sin( yaw[1] ) * 70, 12 );
    level thread maps\mp\zombies\_zm_powerups::specific_powerup_drop( pname, spot );
    self menu_message( "^6Power-up: " + label );
}

airx_drop_all_powerups()
{
    self endon( "disconnect" );
    self endon( "death" );
    if ( isdefined( level.airx_drop_busy ) && level.airx_drop_busy )
    {
        self menu_message( "^1Power-ups already dropping" );
        return;
    }
    level.airx_drop_busy = 1;
    level thread airx_drop_all_worker( self );
}

airx_drop_all_worker( p )
{
    names = [];
    names[0] = "full_ammo";
    names[1] = "insta_kill";
    names[2] = "double_points";
    names[3] = "carpenter";
    names[4] = "fire_sale";
    for ( i = 0; i < names.size; i++ )
    {
        if ( !airx_player_ready( p ) ) break;
        if ( airx_powerup_available( names[i] ) )
        {
            p drop_powerup( names[i], names[i] );
            wait 0.3;
        }
    }
    level.airx_drop_busy = 0;
}

airx_prop_space()
{
    if ( !isdefined( level.airx_props ) ) level.airx_props = [];
    live = [];
    keys = getarraykeys( level.airx_props );
    for ( i = 0; i < keys.size; i++ )
    {
        e = level.airx_props[keys[i]];
        if ( isdefined( e ) ) live[live.size] = e;
    }
    level.airx_props = live;
    return 24 - live.size;
}

airx_make_prop( mdl, pos )
{
    ent = spawn( "script_model", pos );
    if ( isdefined( ent ) )
    {
        ent setmodel( mdl );
        level.airx_props[level.airx_props.size] = ent;
    }
    return ent;
}

spawn_prop( mdl, label )
{
    if ( !airx_player_ready( self ) ) return;
    if ( !airx_model_available( mdl ) )
    {
        self menu_message( "^1" + label + " not available on this map" );
        return;
    }
    if ( airx_prop_space() < 1 )
    {
        self menu_message( "^1Prop limit reached; delete spawned props" );
        return;
    }
    pos = self trace_crosshair();
    if ( !isdefined( pos ) ) return;
    ent = airx_make_prop( mdl, pos + ( 0, 0, 16 ) );
    if ( isdefined( ent ) ) self menu_message( "^6Spawned: " + label );
}

spawn_sky_platform()
{
    if ( !airx_player_ready( self ) ) return;
    mdl = "t6_wpn_zmb_shield_world";
    if ( !airx_model_available( mdl ) )
    {
        self menu_message( "^1Platform model not available on this map" );
        return;
    }
    if ( airx_prop_space() < 9 )
    {
        self menu_message( "^1Prop limit reached; delete spawned props" );
        return;
    }
    base = self.origin + ( 0, 0, 300 );
    made = 0;
    for ( ix = -1; ix <= 1; ix++ )
    {
        for ( iy = -1; iy <= 1; iy++ )
        {
            ent = airx_make_prop( mdl, base + ( ix * 44, iy * 44, 0 ) );
            if ( isdefined( ent ) ) made++;
        }
    }
    if ( made == 9 )
    {
        self setorigin( base + ( 0, 0, 24 ) );
        self menu_message( "^6Sky Platform Spawned" );
    }
    else
        self menu_message( "^1Could not spawn the whole platform" );
}

explode_crosshair()
{
    pos = self trace_crosshair();
    if ( !isdefined( pos ) )
    {
        self menu_message( "^1Target not available on this map" );
        return;
    }
    airx_fx( 6, pos );
    radiusdamage( pos, 260, 10000, 2000, self );
    earthquake( 0.5, 1.5, pos, 600 );
}

airx_skybase_exists()
{
    if ( !isdefined( level.airx_skybase_props ) || level.airx_skybase_props.size == 0 )
        return 0;
    return isdefined( level.airx_skybase_props[0] );
}

airx_skybase_contains( pos )
{
    base = level.airx_skybase;
    if ( !isdefined( base ) ) return 0;
    if ( pos[0] < base[0] - 88 || pos[0] > base[0] + 88 ) return 0;
    if ( pos[1] < base[1] - 88 || pos[1] > base[1] + 88 ) return 0;
    return 1;
}

build_skybase()
{
    if ( !airx_player_ready( self ) ) return;
    if ( airx_skybase_exists() )
    {
        self teleport_skybase();
        return;
    }
    mdl = "t6_wpn_zmb_shield_world";
    if ( !airx_model_available( mdl ) )
    {
        mdl = "zombie_teddybear";
        if ( !airx_model_available( mdl ) )
        {
            self menu_message( "^1Skybase model not available on this map" );
            return;
        }
    }
    if ( airx_prop_space() < 16 )
    {
        self menu_message( "^1Skybase needs 16 free props; delete spawned props" );
        return;
    }
    base = self.origin + ( 0, 0, 1200 );
    level.airx_skybase = base;
    level.airx_skybase_props = [];
    for ( ix = 0; ix < 4; ix++ )
    {
        for ( iy = 0; iy < 4; iy++ )
        {
            ent = airx_make_prop( mdl, base + ( -66 + ix * 44, -66 + iy * 44, 0 ) );
            if ( !isdefined( ent ) )
            {
                self airx_clear_skybase();
                self menu_message( "^1Could not build Skybase" );
                return;
            }
            level.airx_skybase_props[level.airx_skybase_props.size] = ent;
        }
    }
    level.airx_skybase_active = 1;
    level notify( "airx_skybase_stop" );
    level thread airx_skybase_loop();
    self teleport_skybase();
}

teleport_skybase()
{
    if ( !airx_player_ready( self ) ) return;
    if ( !airx_skybase_exists() )
    {
        self menu_message( "^1Build a Skybase first" );
        return;
    }
    if ( isdefined( self.mod_ufo ) && self.mod_ufo )
        self toggle_ufo();
    if ( !isdefined( self.airx_on_skybase ) || !self.airx_on_skybase )
        self.airx_skybase_return = self.origin;
    self.airx_on_skybase = 1;
    self setorigin( level.airx_skybase + ( 0, 0, 24 ) );
    self setvelocity( ( 0, 0, 0 ) );
    self menu_message( "^6Teleported to Skybase" );
}

airx_skybase_tick()
{
    if ( !isdefined( level.players ) ) return;
    base = level.airx_skybase;
    floor_z = base[2] + 24;
    for ( i = 0; i < level.players.size; i++ )
    {
        plr = level.players[i];
        if ( !isdefined( plr ) ) continue;
        if ( !isalive( plr ) )
        {
            plr.airx_on_skybase = 0;
            continue;
        }
        pos = plr.origin;
        if ( isdefined( plr.mod_ufo ) && plr.mod_ufo )
        {
            if ( !airx_skybase_contains( pos ) )
                plr.airx_on_skybase = 0;
            continue;
        }
        if ( !airx_skybase_contains( pos ) || pos[2] > floor_z + 300 )
        {
            plr.airx_on_skybase = 0;
            continue;
        }
        if ( !isdefined( plr.airx_on_skybase ) || !plr.airx_on_skybase )
        {
            if ( pos[2] >= floor_z - 32 && pos[2] <= floor_z + 32 )
            {
                plr.airx_on_skybase = 1;
                plr.airx_skybase_return = base - ( 0, 0, 1200 );
            }
            continue;
        }
        if ( pos[2] < base[2] - 250 )
        {
            plr.airx_on_skybase = 0;
            continue;
        }
        if ( pos[2] <= floor_z )
        {
            vel = plr getvelocity();
            if ( pos[2] < floor_z )
                plr setorigin( ( pos[0], pos[1], floor_z ) );
            if ( vel[2] < 0 )
                plr setvelocity( ( vel[0], vel[1], 0 ) );
        }
    }
}

airx_skybase_loop()
{
    level endon( "airx_skybase_stop" );
    level endon( "end_game" );
    for ( ;; )
    {
        if ( !isdefined( level.airx_skybase_active ) || !level.airx_skybase_active || !airx_skybase_exists() )
            return;
        airx_skybase_tick();
        wait 0.05;
    }
}

airx_clear_skybase()
{
    level.airx_skybase_active = 0;
    level notify( "airx_skybase_stop" );
    if ( isdefined( level.players ) )
    {
        for ( i = 0; i < level.players.size; i++ )
        {
            plr = level.players[i];
            if ( isdefined( plr ) && isdefined( plr.airx_on_skybase ) && plr.airx_on_skybase )
            {
                plr.airx_on_skybase = 0;
                if ( isalive( plr ) && isdefined( plr.airx_skybase_return ) && airx_skybase_contains( plr.origin ) )
                {
                    plr setorigin( plr.airx_skybase_return );
                    plr setvelocity( ( 0, 0, 0 ) );
                }
            }
        }
    }
    if ( isdefined( level.airx_skybase_props ) )
    {
        for ( i = 0; i < level.airx_skybase_props.size; i++ )
        {
            ent = level.airx_skybase_props[i];
            if ( isdefined( ent ) ) ent delete();
        }
    }
    level.airx_skybase_props = [];
    level.airx_skybase = undefined;
    airx_prop_space();
}

delete_skybase()
{
    if ( !airx_skybase_exists() )
    {
        self menu_message( "^1No Skybase to delete" );
        return;
    }
    self airx_clear_skybase();
    self menu_message( "^6Skybase deleted" );
}

delete_all_props()
{
    if ( isdefined( level.airx_skybase_active ) && level.airx_skybase_active )
        self airx_clear_skybase();
    if ( isdefined( level.airx_props ) )
    {
        for ( i = 0; i < level.airx_props.size; i++ )
        {
            if ( isdefined( level.airx_props[i] ) )
            {
                level.airx_props[i] delete();
            }
        }
    }
    level.airx_props = [];
    self menu_message( "^6All Props Deleted" );
}

kill_all_zombies()
{
    z = getaiarray( "axis" );
    for ( i = 0; i < z.size; i++ )
    {
        if ( isalive( z[i] ) )
        {
            z[i] dodamage( z[i].health + 9999, self.origin, self );
        }
    }
    self menu_message( "^6Killed " + z.size + " Zombies" );
}

toggle_freeze_zombies()
{
    level.airx_zfreeze = !level.airx_zfreeze;
    z = getaiarray( "axis" );
    for ( i = 0; i < z.size; i++ )
    {
        z[i] freezecontrols( level.airx_zfreeze );
    }
    if ( level.airx_zfreeze ) setdvar( "g_ai", "0" );
    else setdvar( "g_ai", "1" );
}

tp_zombies_crosshair()
{
    pos = self trace_crosshair();
    if ( !isdefined( pos ) )
    {
        self menu_message( "^1Target not available on this map" );
        return;
    }
    z = getaiarray( "axis" );
    for ( i = 0; i < z.size; i++ )
    {
        if ( isalive( z[i] ) ) z[i] setorigin( pos + ( 0, 0, 8 ) );
    }
    self menu_message( "^6Teleported " + z.size + " Zombies" );
}

tp_zombies_me()
{
    fwd = self ufo_forward( self getplayerangles() );
    pos = self.origin + ( fwd[0] * 100, fwd[1] * 100, 8 );
    z = getaiarray( "axis" );
    for ( i = 0; i < z.size; i++ )
    {
        if ( isalive( z[i] ) ) z[i] setorigin( pos );
    }
    self menu_message( "^6Brought " + z.size + " Zombies" );
}

oneshot_zombies()
{
    z = getaiarray( "axis" );
    for ( i = 0; i < z.size; i++ )
    {
        if ( isalive( z[i] ) ) z[i].health = 1;
    }
    self menu_message( "^6One-Shot Zombies Applied" );
}

skip_rounds( n )
{
    if ( isdefined( level.round_number ) )
    {
        level.round_number = level.round_number + ( n - 1 );
        self kill_all_zombies();
        self menu_message( "^6Skipped +" + n + " Rounds" );
    }
}

show_zombie_count()
{
    z = getaiarray( "axis" );
    r = 1;
    if ( isdefined( level.round_number ) ) r = level.round_number;
    self menu_message( "^6Round " + r + " | Alive Zombies: " + z.size );
}

airx_effect( key )
{
    if ( isdefined( level._effect ) && isdefined( level._effect[key] ) )
        return level._effect[key];
    return undefined;
}

airx_get_fx( mode )
{
    fx = undefined;
    if ( mode == 1 )
    {
        fx = airx_effect( "lava_burning" );
        if ( !isdefined( fx ) ) fx = airx_effect( "character_fire_death_torso" );
    }
    else if ( mode == 2 )
    {
        fx = airx_effect( "switch_sparks" );
        if ( !isdefined( fx ) ) fx = airx_effect( "tesla_head_light" );
    }
    else if ( mode == 3 ) fx = airx_effect( "headshot_nochunks" );
    else if ( mode == 4 ) fx = airx_effect( "packapunch_fx" );
    else if ( mode == 5 )
    {
        if ( airx_powerup_available( "nuke" ) && isdefined( level.zombie_powerups["nuke"].fx ) )
            fx = level.zombie_powerups["nuke"].fx;
    }
    else if ( mode == 6 ) fx = airx_effect( "def_explosion" );
    return fx;
}

airx_fx( mode, pos )
{
    fx = airx_get_fx( mode );
    if ( isdefined( fx ) && isdefined( pos ) )
        playfx( fx, pos );
}

airx_weapon_available( weap )
{
    if ( !isdefined( weap ) || weap == "" || weap == "none" ) return 0;
    included = 0;
    if ( isdefined( level.zombie_include_weapons ) && isdefined( level.zombie_include_weapons[weap] ) )
        included = 1;
    if ( isdefined( level.zombie_weapons ) && isdefined( level.zombie_weapons[weap] ) )
    {
        if ( included || !isdefined( level.zombie_include_weapons ) )
            return 1;
    }
    if ( weap == "bowie_knife_zm" && isdefined( level.zombie_melee_weapon_list ) && isdefined( level.zombie_melee_weapon_list[weap] ) )
        return 1;
    return 0;
}

menu_valid_weapon( w )
{
    if ( !isdefined( w ) || w == "none" || w == "" )
        return 0;
    return self hasweapon( w );
}

menu_current_weapon()
{
    hidden = 0;
    if ( isdefined( self.menu_open ) && self.menu_open ) hidden = 1;
    if ( isdefined( self.mod_ufo ) && self.mod_ufo ) hidden = 1;
    if ( hidden && self menu_valid_weapon( self.menu_last_weapon ) )
        return self.menu_last_weapon;

    w = self getcurrentweapon();
    if ( self menu_valid_weapon( w ) )
        return w;
    return "none";
}

menu_capture_weapon()
{
    previous = self.menu_last_weapon;
    w = self getcurrentweapon();
    if ( self menu_valid_weapon( w ) && !( isdefined( self.mod_ufo ) && self.mod_ufo && self menu_valid_weapon( previous ) ) )
        self.menu_last_weapon = w;
    else if ( self menu_valid_weapon( previous ) )
        self.menu_last_weapon = previous;
    else
    {
        self.menu_last_weapon = undefined;
        primaries = self getweaponslistprimaries();
        if ( isdefined( primaries ) && primaries.size > 0 )
            self.menu_last_weapon = primaries[0];
    }
}

menu_select_weapon( w )
{
    self.menu_last_weapon = w;
    self.menu_pending_weapon = w;
    self switchtoweapon( w );
}

menu_apply_pending_weapon()
{
    w = self.menu_pending_weapon;
    self.menu_pending_weapon = undefined;
    if ( !airx_player_ready( self ) )
        return;
    if ( self menu_valid_weapon( w ) )
        self switchtoweapon( w );
}

menu_weapon_limit()
{
    return maps\mp\zombies\_zm_utility::get_player_weapon_limit( self );
}

menu_primary_for_current( current )
{
    primaries = self getweaponslistprimaries();
    if ( !isdefined( primaries ) || primaries.size == 0 )
        return "none";
    for ( i = 0; i < primaries.size; i++ )
    {
        if ( isdefined( current ) && primaries[i] == current )
            return current;
    }
    if ( isdefined( current ) && current != "none" && current != "" )
    {
        parts = strtok( current, "+" );
        base = current;
        if ( isdefined( parts ) && parts.size > 0 ) base = parts[0];
        for ( i = 0; i < primaries.size; i++ )
        {
            alt = weaponaltweaponname( primaries[i] );
            if ( isdefined( alt ) && alt != "none" && alt != "" && alt == current )
                return primaries[i];
            other = strtok( primaries[i], "+" );
            if ( isdefined( other ) && other.size > 0 && other[0] == base )
                return primaries[i];
        }
    }
    return primaries[primaries.size - 1];
}

give_zm_weapon( weap, label )
{
    if ( !airx_player_ready( self ) )
    {
        self menu_message( "^1Cannot give weapons while down" );
        return;
    }
    if ( !airx_weapon_available( weap ) )
    {
        self menu_message( "^1" + label + " not on this map" );
        return;
    }
    special = 0;
    if ( weap == "cymbal_monkey_zm" || weap == "bowie_knife_zm" ) special = 1;
    if ( self hasweapon( weap ) )
    {
        self givemaxammo( weap );
        if ( !special ) self menu_select_weapon( weap );
        self menu_message( "^6Max Ammo: " + label );
        return;
    }

    removed = [];
    clips = [];
    stocks = [];
    if ( !special )
    {
        self maps\mp\zombies\_zm_weapons::take_fallback_weapon();
        limit = self menu_weapon_limit();
        current = self menu_current_weapon();
        primaries = self getweaponslistprimaries();
        count = primaries.size;
        for ( i = 0; i < count; i++ )
        {
            primaries = self getweaponslistprimaries();
            if ( primaries.size < limit ) break;
            old = self menu_primary_for_current( current );
            removed[removed.size] = old;
            clips[clips.size] = self getweaponammoclip( old );
            stocks[stocks.size] = self getweaponammostock( old );
            self takeweapon( old );
        }
    }

    // Keep the existing Bowie Knife path: the stock melee path switches back
    // to the current weapon, which is unavailable while the menu is open.
    if ( weap == "bowie_knife_zm" )
        self giveweapon( weap );
    else
        self maps\mp\zombies\_zm_weapons::weapon_give( weap, 0, 0, 1 );
    if ( !self hasweapon( weap ) )
    {
        for ( i = 0; i < removed.size; i++ )
        {
            self giveweapon( removed[i] );
            self setweaponammoclip( removed[i], clips[i] );
            self setweaponammostock( removed[i], stocks[i] );
        }
        if ( removed.size > 0 )
            self menu_select_weapon( removed[0] );
        self menu_message( "^1Could not give: " + label );
        return;
    }
    self givemaxammo( weap );
    if ( !special ) self menu_select_weapon( weap );
    self menu_message( "^6Given: " + label );
}


pap_current_weapon()
{
    if ( !airx_player_ready( self ) )
    {
        self menu_message( "^1Cannot upgrade weapons while down" );
        return;
    }
    w = self menu_current_weapon();
    if ( !isdefined( w ) || w == "none" || w == "" )
    {
        self menu_message( "^1No weapon held" );
        return;
    }
    parts = strtok( w, "+" );
    if ( !isdefined( parts ) || parts.size < 1 ) return;
    base = tolower( parts[0] );
    if ( !isdefined( level.zombie_weapons ) || !isdefined( level.zombie_weapons_upgraded ) )
    {
        self menu_message( "^1Pack-a-Punch unavailable on this map" );
        return;
    }
    if ( isdefined( level.zombie_weapons_upgraded[base] ) )
    {
        self menu_message( "^1Weapon is already upgraded" );
        return;
    }
    if ( !isdefined( level.zombie_weapons[base] ) || !isdefined( level.zombie_weapons[base].upgrade_name ) )
    {
        self menu_message( "^1Cannot Pack-a-Punch this weapon" );
        return;
    }
    up = level.zombie_weapons[base].upgrade_name;
    if ( up == "" || up == "none" || !isdefined( level.zombie_weapons_upgraded[up] ) )
    {
        self menu_message( "^1Upgrade not available on this map" );
        return;
    }
    if ( !maps\mp\zombies\_zm_weapons::can_upgrade_weapon( w ) )
    {
        self menu_message( "^1Cannot Pack-a-Punch this weapon" );
        return;
    }
    up = maps\mp\zombies\_zm_weapons::get_upgrade_weapon( w, 0 );
    if ( !isdefined( up ) || up == "" || up == "none" || up == w )
    {
        self menu_message( "^1No upgrade found" );
        return;
    }
    clip = self getweaponammoclip( w );
    stock = self getweaponammostock( w );
    self takeweapon( w );
    self giveweapon( up, 0, self maps\mp\zombies\_zm_weapons::get_pack_a_punch_weapon_options( up ) );
    if ( !self hasweapon( up ) )
    {
        if ( !self hasweapon( w ) )
        {
            self giveweapon( w );
            self setweaponammoclip( w, clip );
            self setweaponammostock( w, stock );
        }
        self menu_select_weapon( w );
        self menu_message( "^1Upgrade failed; original weapon kept" );
        return;
    }
    self givemaxammo( up );
    self menu_select_weapon( up );
    self menu_message( "^6Pack-a-Punched!" );
}

set_vision( vname, label )
{
    if ( vname == "default" )
    {
        // Stock zombies restores the vision named after the current map.
        vname = getdvar( "mapname" );
        if ( !isdefined( vname ) || vname == "" )
        {
            vname = "zombie_neutral";
            if ( isdefined( level.zombie_visionset ) && level.zombie_visionset != "" )
                vname = level.zombie_visionset;
        }
        self setblur( 0, 0 );
        self.mod_blur = 0;
        visionsetnaked( vname, 0 );
        self menu_load_page( 4, 1 );
        self menu_message( "^6Vision: " + label );
        return;
    }
    visionsetnaked( vname, 0.5 );
    self menu_message( "^6Vision: " + label );
}

menu_remote_loop()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        cmd = getdvar( "zombie_devgui" );
        src = "zombie_devgui";
        if ( !isdefined( cmd ) || cmd == "" || cmd == "airxidle" )
        {
            cmd = getdvar( "airx_cmd" );
            src = "airx_cmd";
        }
        if ( isdefined( cmd ) && cmd != "" && cmd != "airxidle" )
        {
            setdvar( src, "airxidle" );
            if ( cmd == "open" )
            {
                if ( !self.menu_open ) self menu_open_ui();
            }
            else if ( cmd == "close" )
            {
                if ( self.menu_open ) self menu_close_ui();
            }
            else if ( cmd == "back" )
            {
                if ( self.menu_open ) self menu_back();
            }
            else if ( cmd == "down" )
            {
                if ( self.menu_open ) self menu_move( 1 );
            }
            else if ( cmd == "up" )
            {
                if ( self.menu_open ) self menu_move( -1 );
            }
            else if ( cmd == "select" )
            {
                if ( self.menu_open ) self menu_select();
            }
        }
        wait 0.1;
    }
}

menu_needs_hint( p, c )
{
    if ( p == 1 && ( c == 2 || c == 11 || c == 12 || c == 13 ) ) return 1;
    if ( p == 2 && ( c == 0 || c == 1 || c == 2 || c == 5 || c == 6 || c == 9 ) ) return 1;
    if ( p == 9 && ( c == 0 || c == 1 ) ) return 1;
    if ( p == 10 && c >= 0 && c <= 5 ) return 1;
    if ( p == 11 && c >= 0 && c <= 10 ) return 1;
    if ( p == 14 && c == 2 ) return 1;
    if ( p == 13 && c == 5 ) return 1;
    if ( p == 19 && ( c == 0 || c == 1 ) ) return 1;
    if ( p == 20 && ( c == 0 || c == 1 || c == 2 ) ) return 1;
    return 0;
}

menu_usage_hint( p, c )
{
    if ( p == 18 ) return "opens this player's options; select with X";
    if ( p == 21 ) return "Jiggy Menu v1.0 by Airxzia; press O to go back";
    if ( p == 0 ) return menu_hint_0( c );
    if ( p == 1 ) return menu_hint_1( c );
    if ( p == 2 ) return menu_hint_2( c );
    if ( p == 3 ) return menu_hint_3( c );
    if ( p == 4 ) return menu_hint_4( c );
    if ( p == 5 ) return menu_hint_5( c );
    if ( p == 6 ) return menu_hint_6( c );
    if ( p == 7 ) return menu_hint_7( c );
    if ( p == 8 ) return menu_hint_8( c );
    if ( p == 9 ) return menu_hint_9( c );
    if ( p == 10 ) return menu_hint_10( c );
    if ( p == 11 ) return menu_hint_11( c );
    if ( p == 12 ) return menu_hint_12( c );
    if ( p == 13 ) return menu_hint_13( c );
    if ( p == 14 ) return menu_hint_14( c );
    if ( p == 15 ) return menu_hint_15( c );
    if ( p == 16 ) return menu_hint_16( c );
    if ( p == 17 ) return menu_hint_17( c );
    if ( p == 19 ) return menu_hint_19( c );
    if ( p == 20 ) return menu_hint_20( c );
    return "press O to go back";
}

menu_hint_0( c )
{
    if ( c == 0 ) return "opens core player cheats; press X on a mod to toggle it";
    if ( c == 1 ) return "opens extra combat and movement mods; select one with X";
    if ( c == 2 ) return "opens points and perks; only perks available on this map are given";
    if ( c == 3 ) return "opens screen filters; choose Default Vision to restore normal view";
    if ( c == 4 ) return "opens weapon selection; press X to receive a weapon";
    if ( c == 5 ) return "opens cosmetic effects around your character";
    if ( c == 6 ) return "opens settings that affect the whole game";
    if ( c == 7 ) return "opens banner and chat options for all players";
    if ( c == 8 ) return "opens automatic aiming and zombie-killing mods";
    if ( c == 9 ) return "opens effects triggered when you fire with R2";
    if ( c == 10 ) return "opens cosmetic character models; Reset Model restores yours";
    if ( c == 11 ) return "opens power-ups; walk over dropped items to collect them";
    if ( c == 12 ) return "opens object spawning; aim at the desired spot before selecting";
    if ( c == 13 ) return "opens controls for zombies and rounds";
    if ( c == 14 ) return "opens pranks; choose a target first in Clients Menu";
    if ( c == 15 ) return "opens host diagnostics and access controls";
    if ( c == 16 ) return "opens menu colors and the close option";
    if ( c == 17 ) return "lists players; select one to apply actions to them";
    if ( c == 18 ) return "opens actions that affect multiple players at once";
    if ( c == 19 ) return "shows who made this menu; press O to go back";
    return "press O to go back";
}

menu_hint_1( c )
{
    if ( c == 0 ) return "you take no damage; select again to turn it off";
    if ( c == 1 ) return "refills your current weapon and ammo; close menu and fire with R2";
    if ( c == 2 ) return "fly through walls; R2/Sprint forward, L2 back";
    if ( c == 3 ) return "move twice as fast with the left stick";
    if ( c == 4 ) return "hides your character model; select again to show it";
    if ( c == 5 ) return "shows your character from behind the camera";
    if ( c == 6 ) return "waiting for this map's perks to apply; check your perk icons";
    if ( c == 7 ) return "hold a weapon and select this to refill it";
    if ( c == 8 ) return "wider 100-degree view; Default FOV restores 65";
    if ( c == 9 ) return "very wide 120-degree view; Default FOV restores 65";
    if ( c == 10 ) return "normal 65-degree view restored";
    if ( c == 11 ) return "close the menu and press or hold X to jump again in midair";
    if ( c == 12 ) return "current location saved; use Load Position to return here";
    if ( c == 13 ) return "returned to your saved location";
    if ( c == 14 ) return "use when down to get back up";
    if ( c == 15 ) return "kills your character; use only if you want to die";
    return "press O to go back";
}

menu_hint_2( c )
{
    if ( c == 9 ) return "turns off the out-of-bounds death barrier for you only; use on sky platforms";
    if ( c == 0 ) return "close the menu and hold X to rise; release X to fall";
    if ( c == 1 ) return "close the menu and press O to blast nearby zombies";
    if ( c == 2 ) return "close the menu and reload to shock nearby zombies";
    if ( c == 3 ) return "shakes the camera near you for 4 seconds";
    if ( c == 4 ) return "queueing faster shooting and reloading; close menu and fire with R2";
    if ( c == 5 ) return "close the menu and fire with R2 to drop prone";
    if ( c == 6 ) return "aim first, then select to move to the spot under your crosshair";
    if ( c == 7 ) return "health set to 5000; select again whenever you need a refill";
    if ( c == 8 ) return "God Mode, Infinite Ammo, Super Speed and available perks";
    return "press O to go back";
}

menu_hint_3( c )
{
    if ( c == 0 ) return "added 10,000 points; spend them on doors, weapons and perks";
    if ( c == 1 ) return "added 100,000 points; spend them around the map";
    if ( c == 2 ) return "points set to 1,000,000 for shopping";
    if ( c == 3 ) return "points reset to the starting amount of 500";
    if ( c == 4 ) return "adds extra health so you can survive more hits";
    if ( c == 5 ) return "speeds up reviving; in solo, lets you revive yourself";
    if ( c == 6 ) return "makes reloading faster";
    if ( c == 7 ) return "increases your weapon's fire rate";
    if ( c == 8 ) return "lets you sprint for longer";
    if ( c == 9 ) return "lets you carry a third weapon; switch with Triangle";
    if ( c == 10 ) return "snaps your aim toward targets when aiming with L2";
    if ( c == 11 ) return "lets you recover your perks after going down";
    if ( c == 12 ) return "removes your perks and cancels pending perks";
    if ( c == 13 ) return "starts this map over from the beginning";
    return "press O to go back";
}

menu_hint_4( c )
{
    if ( c == 0 ) return "normal colors restored";
    if ( c == 1 ) return "black and white filter; Default Vision restores normal colors";
    if ( c == 2 ) return "infrared filter; Default Vision restores normal colors";
    if ( c == 3 ) return "downed-player screen filter; Default Vision restores normal view";
    if ( c == 4 ) return "zombie-style screen filter; Default Vision restores normal view";
    if ( c == 5 ) return "bright flare filter; Default Vision restores normal view";
    if ( c == 6 ) return "blurs your view; select again to clear it";
    if ( c == 7 ) return "flashes other players for 3 seconds; you are not affected";
    return "press O to go back";
}

menu_hint_5( c )
{
    if ( c == 0 ) return "upgrades the weapon in your hand; hold a gun and select this";
    if ( c == 1 ) return "explosive energy gun given; close menu and fire with R2";
    if ( c == 2 ) return "three-round energy rifle given; close menu and fire with R2";
    if ( c == 3 ) return "assault rifle given; close menu and fire with R2";
    if ( c == 4 ) return "light machine gun given; close menu and fire with R2";
    if ( c == 5 ) return "high-capacity machine gun given; close menu and fire with R2";
    if ( c == 6 ) return "revolver given; close menu and aim with L2, fire with R2";
    if ( c == 7 ) return "submachine gun given; close menu and fire with R2";
    if ( c == 8 ) return "sniper rifle given; close menu and aim with L2, fire with R2";
    if ( c == 9 ) return "heavy sniper rifle given; close menu and aim with L2";
    if ( c == 10 ) return "five-shot shotgun revolver given; close menu and fire with R2";
    if ( c == 11 ) return "pistol given; close menu and fire with R2";
    if ( c == 12 ) return "rocket launcher given; close menu and fire at distant targets";
    if ( c == 13 ) return "grenade launcher given; close menu and fire with R2";
    if ( c == 14 ) return "throw them to distract zombies and lead them away";
    if ( c == 15 ) return "stronger melee weapon given; press R3 to knife zombies";
    if ( c == 16 ) return "removes all your weapons; choose another weapon to get a new one";
    return "press O to go back";
}

menu_hint_6( c )
{
    if ( c == 0 ) return "cosmetic flames around you; select again to remove them";
    if ( c == 1 ) return "cosmetic electricity around you; select again to remove it";
    if ( c == 2 ) return "cosmetic blood effect around you; select again to remove it";
    if ( c == 3 ) return "cosmetic Pack-a-Punch aura; this does not upgrade weapons";
    if ( c == 4 ) return "cosmetic nuke aura; this does not kill zombies";
    if ( c == 5 ) return "cosmetic bursts at your feet; these do no damage";
    if ( c == 6 ) return "removes the cosmetic effect from your character";
    return "press O to go back";
}

menu_hint_7( c )
{
    if ( c == 0 ) return "low gravity for everyone; select again for normal gravity";
    if ( c == 1 ) return "higher jumps for everyone; close menu and press X";
    if ( c == 2 ) return "game runs at half speed; Normal Timescale resets it";
    if ( c == 3 ) return "game runs 1.5 times faster; Normal Timescale resets it";
    if ( c == 4 ) return "normal game speed restored";
    if ( c == 5 ) return "moves all players faster; select again for normal speed";
    if ( c == 6 ) return "restarts the current match";
    if ( c == 7 ) return "leaves this match and returns to the lobby";
    return "press O to go back";
}

menu_hint_8( c )
{
    if ( c == 0 ) return "shows the menu welcome banner in the center of every screen";
    if ( c == 1 ) return "shows your name to everyone as the host";
    if ( c == 2 ) return "shows the menu controls to every player";
    if ( c == 3 ) return "sends the Jiggy Menu message to game chat";
    if ( c == 4 ) return "sends the menu author's credit to game chat";
    if ( c == 5 ) return "asks other players in chat if they want menu access";
    if ( c == 6 ) return "sends a friendly GG message to game chat";
    if ( c == 7 ) return "posts the menu name in chat every 2 seconds; select again to stop";
    return "press O to go back";
}

menu_hint_9( c )
{
    if ( c == 0 ) return "close the menu and hold L2 to aim at the nearest zombie";
    if ( c == 1 ) return "close the menu and fire with R2; each shot kills the nearest zombie";
    if ( c == 2 ) return "automatically kills zombies that come close to you";
    if ( c == 3 ) return "turns off all automatic aiming and zombie-killing mods";
    return "press O to go back";
}

menu_hint_10( c )
{
    if ( c == 0 ) return "close the menu and fire with R2 to explode at your crosshair";
    if ( c == 1 ) return "close the menu and fire with R2 to add a Ray Gun shot";
    if ( c == 2 ) return "close the menu and fire with R2 to add a rocket";
    if ( c == 3 ) return "close the menu, aim and fire with R2 to teleport there";
    if ( c == 4 ) return "close the menu and fire with R2 to shake the camera there";
    if ( c == 5 ) return "close the menu and fire with R2 to burn zombies at your crosshair";
    if ( c == 6 ) return "restores normal bullets; close the menu and fire with R2";
    return "press O to go back";
}

menu_hint_11( c )
{
    if ( c >= 0 && c <= 10 ) return "Model set - turn on 3rd Person to see it";
    return "press O to go back";
}

menu_hint_12( c )
{
    if ( c == 0 ) return "dropped in front of you; walk over it to refill all ammo";
    if ( c == 1 ) return "dropped in front of you; collect it to kill zombies with one hit";
    if ( c == 2 ) return "dropped in front of you; collect it to earn twice the points";
    if ( c == 3 ) return "dropped in front of you; collect it to kill current zombies";
    if ( c == 4 ) return "dropped in front of you; collect it to repair all barriers";
    if ( c == 5 ) return "dropped in front of you; collect it for cheap Mystery Box spins";
    if ( c == 6 ) return "dropping several power-ups in front of you; walk over to collect";
    return "press O to go back";
}

menu_hint_13( c )
{
    if ( c == 0 ) return "decorative bear; aim before selecting to place it at your crosshair";
    if ( c == 1 ) return "decorative nuke; aim before selecting to place it at your crosshair";
    if ( c == 2 ) return "decorative Ray Gun; aim before selecting to place it";
    if ( c == 3 ) return "decorative monkey; aim before selecting to place it";
    if ( c == 4 ) return "builds a platform above you and moves you onto it";
    if ( c == 5 ) return "aim first, then select to explode the spot under your crosshair";
    if ( c == 6 ) return "removes all objects and platforms spawned by this menu";
    return "press O to go back";
}

menu_hint_14( c )
{
    if ( c == 0 ) return "kills all zombies currently alive";
    if ( c == 1 ) return "stops zombie movement; select again to let them move";
    if ( c == 2 ) return "aim first, then select to move living zombies to your crosshair";
    if ( c == 3 ) return "moves living zombies to a spot in front of you";
    if ( c == 4 ) return "sets current zombies to 1 health; fire with R2 to finish them";
    if ( c == 5 ) return "ends this round and brings on the next one";
    if ( c == 6 ) return "advances five rounds; new zombies appear with the later round";
    if ( c == 7 ) return "advances ten rounds; new zombies appear with the later round";
    if ( c == 8 ) return "shows the current round and number of living zombies";
    return "press O to go back";
}

menu_hint_15( c )
{
    if ( c == 0 ) return "posts the menu name in chat every 2 seconds; select again to stop";
    if ( c == 1 ) return "locks this player's controls; select again to unlock them";
    if ( c == 2 ) return "moves this player high into the air";
    if ( c == 3 ) return "spins this player's camera; select again to stop spinning";
    if ( c == 4 ) return "flashes this player's screen for 3 seconds";
    if ( c == 5 ) return "removes all weapons from this player";
    if ( c == 6 ) return "launches this player upward";
    if ( c == 7 ) return "blurs this player's view";
    return "press O to go back";
}

menu_hint_16( c )
{
    if ( c == 0 ) return "disables joining others, host migration and party merging";
    if ( c == 1 ) return "shows your map coordinates for noting a location";
    if ( c == 2 ) return "shows the direction you are looking";
    if ( c == 3 ) return "shows tracked menu text usage; it clears automatically at 50";
    if ( c == 4 ) return "clears and redraws menu text to prevent text overflow";
    if ( c == 5 ) return "hides the game HUD; select again to show it";
    if ( c == 6 ) return "removes menu access from every non-host player";
    if ( c == 7 ) return "starts this map over from the beginning";
    return "press O to go back";
}

menu_hint_17( c )
{
    if ( c == 0 ) return "changes the menu to purple with a blue highlight";
    if ( c == 1 ) return "changes the menu to dark red";
    if ( c == 2 ) return "changes the menu to green";
    if ( c == 3 ) return "changes the menu to cyan";
    if ( c == 4 ) return "changes the menu to amber";
    if ( c == 5 ) return "closes the menu; press L2+R3 to reopen";
    return "press O to go back";
}

menu_hint_19( c )
{
    if ( c == 0 ) return "gives all other players basic menu access with L2+R3";
    if ( c == 1 ) return "gives all other players VIP menu access with L2+R3";
    if ( c == 2 ) return "removes menu access from all other players";
    if ( c == 3 ) return "all players take no damage; toggle each player off individually";
    if ( c == 4 ) return "adds 10,000 points to every player";
    if ( c == 5 ) return "gives every available map perk to all players";
    if ( c == 6 ) return "revives all downed players; use after teammates go down";
    if ( c == 7 ) return "moves all other players to your location";
    if ( c == 8 ) return "locks other players' controls; use Unfreeze All to release them";
    if ( c == 9 ) return "restores movement to other players";
    if ( c == 10 ) return "moves all other players high into the air";
    if ( c == 11 ) return "removes weapons from all other players";
    if ( c == 12 ) return "flashes all other players for 3 seconds";
    return "press O to go back";
}

menu_hint_20( c )
{
    if ( c == 0 ) return "gives this player basic menu access; they open it with L2+R3";
    if ( c == 1 ) return "gives this player VIP menu access; they open it with L2+R3";
    if ( c == 2 ) return "gives this player access to admin and client menus";
    if ( c == 3 ) return "removes this player's menu access";
    if ( c == 4 ) return "this player takes no damage; select again to turn it off";
    if ( c == 5 ) return "adds 10,000 points to this player";
    if ( c == 6 ) return "queues every perk available on this map for this player";
    if ( c == 7 ) return "use when this player is down to revive them";
    if ( c == 8 ) return "moves this player to your location";
    if ( c == 9 ) return "moves you to this player's location";
    if ( c == 10 ) return "locks this player's controls; select again to unlock them";
    if ( c == 11 ) return "moves this player high into the air";
    if ( c == 12 ) return "spins this player's camera; select again to stop spinning";
    if ( c == 13 ) return "flashes this player's screen for 3 seconds";
    if ( c == 14 ) return "removes all weapons from this player";
    if ( c == 15 ) return "kills this player";
    if ( c == 16 ) return "removes this player from the game; host only";
    return "press O to go back";
}

menu_off_hint( p, c )
{
    if ( p == 1 )
    {
        if ( c == 0 ) return "you can take damage again";
        if ( c == 1 ) return "ammo is used normally; use Give Max Ammo to refill";
        if ( c == 2 ) return "back on foot with normal movement";
        if ( c == 3 ) return "normal movement speed restored";
        if ( c == 4 ) return "your character is visible again";
        if ( c == 5 ) return "first-person camera restored";
        if ( c == 11 ) return "normal jumping restored";
    }
    if ( p == 2 )
    {
        if ( c == 0 || c == 1 ) return "normal jumping and stance controls restored";
        if ( c == 2 ) return "reloading no longer shocks nearby zombies";
        if ( c == 3 ) return "normal camera restored";
        if ( c == 4 ) return "normal firing and reloading restored";
        if ( c == 5 ) return "firing no longer makes you prone";
    }
    if ( p == 4 ) return "clear view restored";
    if ( p == 6 ) return "cosmetic effect removed; choose another effect to use it";
    if ( p == 7 )
    {
        if ( c == 0 ) return "normal gravity restored for everyone";
        if ( c == 1 ) return "normal jump height restored for everyone";
        if ( c == 5 ) return "normal movement speed restored for everyone";
        return "normal game speed restored";
    }
    if ( ( p == 8 && c == 7 ) || ( p == 15 && c == 0 ) ) return "repeated chat messages stopped";
    if ( p == 9 || p == 10 ) return "close the menu and use L2 to aim and R2 to fire normally";
    if ( p == 14 ) return "zombies can move again";
    if ( p == 15 || p == 20 )
    {
        if ( p == 20 && c == 4 ) return "this player can take damage again";
        if ( ( p == 15 && c == 3 ) || ( p == 20 && c == 12 ) ) return "this player's camera stopped spinning";
        return "this player can use their controls again";
    }
    if ( p == 16 ) return "game HUD is visible again";
    return "select again with X to turn it back on";
}

