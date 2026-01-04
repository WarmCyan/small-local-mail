self: { config, pkgs, lib, ... }:
let
  cfg = config.services.small-local-mail;
in
{
  imports = [];

  options.services.small-local-mail = {
    enable = lib.mkEnableOption "Minimal email server";

    virtualDomain = lib.mkOption {
      type = lib.types.str;
      default = "localhost.arpa";
      description = "A domain must be associated with each email address, use a .arpa to ensure nothing attempts to resolve a domain name external to the local network.";
    };

    users = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
    };
  };

  config = lib.mkIf cfg.enable {
    users.users."vmail" = {
      createHome = true;
      home = "/var/spool/mail/vmail";
      uid = 994;
    };
    users.groups."vmail" = {
      gid = 993;
    };
    users.users."postfix" = {
      createHome = true;
      home = "/var/spool/postfix";
    };

    services.postfix = {
      enable = true;
      enableSubmission = true;
      enableSubmissions = true;

      mapFiles.virtual_mailboxes = pkgs.writeText "small-local-mail-postfix_virtual_mailboxes" ''
        ${lib.concatStringsSep "\n" (
          builtins.map (user: "${user}@${cfg.virtualDomain} ${cfg.virtualDomain}/${user}/Maildir/") cfg.users
        )}
      '';

      settings.main = {
        virtual_mailbox_domains = "${cfg.virtualDomain}";

        virtual_uid_maps = "static:994";
        virtual_gid_maps = "static:993";
        virtual_mailbox_base = "/var/spool/mail/vmail";
        # virtual_mailbox_maps = "hash:/etc/email/virtual_mailbox_maps";
        virtual_mailbox_maps = "hash:/var/lib/postfix/conf/small-local-mail-postfix_virtual_mailboxes";
        mailbox_transport = "lmtp:unix:/var/spool/postfix/dovecot-lmtp";
        virtual_transport = "lmtp:unix:/var/spool/postfix/dovecot-lmtp";

        # local_transport = "lmtp:unix:/var/spool/postfix/dovecot-lmtp";
        # local_recipient_maps = "hash:/etc/email/virtual_mailbox_maps";

        
        smtpd_sasl_type = "dovecot";
        smtpd_sasl_path = "/var/spool/postfix/auth";
        smtpd_sasl_auth_enable = "yes";
        smtpd_recipient_restrictions = "permit_mynetworks, permit_sasl_authenticated, reject_unauth_destination";
      };
    };

    services.dovecot2 = {
      enable = true;
      enablePAM = false;
      # NOTE: password file most be mode 600 and owner/group dovecot2
      createMailUser = true;
      mailUser = "vmail";
      mailGroup = "vmail";
      mailLocation = "maildir:~/Maildir";
      mailboxes = {
        # use rfc standard https://apple.stackexchange.com/a/201346
        All = { auto = "create"; autoexpunge = null; specialUse = "All"; };
        Archive = { auto = "create"; autoexpunge = null; specialUse = "Archive"; };
        Drafts = { auto = "create"; autoexpunge = null; specialUse = "Drafts"; };
        Flagged = { auto = "create"; autoexpunge = null; specialUse = "Flagged"; };
        Junk = { auto = "create"; autoexpunge = "60d"; specialUse = "Junk"; };
        Sent = { auto = "create"; autoexpunge = null; specialUse = "Sent"; };
        Trash = { auto = "create"; autoexpunge = "60d"; specialUse = "Trash"; };
      };
      extraConfig = ''
        auth_default_realm = ${cfg.virtualDomain}
        auth_username_format = %n

        auth_mechanisms = plain
        passdb {
          driver = passwd-file
          args = /etc/email/dovecotusers
        }

        userdb {
          driver = static
          # the full e-mail address inside passwd-file is the username (%u)
          # user@example.com
          # %d for domain_name %n for user_name
          args = uid=vmail gid=vmail username_format=%n home=/var/spool/mail/vmail/%d/%n
        }

        # connection to postfix via lmtp
        service lmtp {
          unix_listener /var/spool/postfix/dovecot-lmtp {
            mode = 0600
            user = postfix
            group = postfix
          }
        }
        service auth {
          unix_listener /var/spool/postfix/auth {
            mode = 0600
            user = postfix
            group = postfix
          }
        }
      '';
      enableLmtp = true;
    };
  };
};
