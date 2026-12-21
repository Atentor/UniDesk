use hbb_common::{bail, config, ResultType};

pub(crate) const NAME: &str = env!("UNIDESK_APP_NAME");
pub(crate) const COMPANY: &str = env!("UNIDESK_COMPANY");
pub(crate) const WEBSITE: &str = env!("UNIDESK_WEBSITE");
pub(crate) const PUBLIC_KEY: &str = env!("UNIDESK_PUBLIC_KEY");
pub(crate) const ID_SERVER: &str = env!("UNIDESK_ID_SERVER");

pub(crate) fn initialize() {
    *config::APP_NAME.write().unwrap() = NAME.to_owned();
    *config::PROD_RENDEZVOUS_SERVER.write().unwrap() = ID_SERVER.to_owned();
    config::DEFAULT_SETTINGS.write().unwrap().extend([
        ("custom-rendezvous-server".into(), ID_SERVER.into()),
        ("api-server".into(), env!("UNIDESK_API_SERVER").into()),
        ("key".into(), PUBLIC_KEY.into()),
    ]);
    config::DEFAULT_LOCAL_SETTINGS
        .write()
        .unwrap()
        .insert("lang".into(), "pt-br".into());
    config::BUILTIN_SETTINGS.write().unwrap().extend([
        ("unidesk-company".into(), COMPANY.into()),
        ("unidesk-website".into(), WEBSITE.into()),
        ("unidesk-source".into(), env!("UNIDESK_SOURCE").into()),
    ]);
}

pub(crate) fn validate_server_key(key: &str) -> ResultType<()> {
    if crate::get_rs_pk(key).is_none() {
        bail!("Chave pública inválida. Confira a chave original do servidor de ID em Configurações → Rede (32 bytes em Base64 canônico).");
    }
    Ok(())
}

pub(crate) fn default_relay_for(id_server: &str) -> Option<&'static str> {
    hbb_common::socket_client::check_port(id_server, config::RENDEZVOUS_PORT)
        .eq_ignore_ascii_case(ID_SERVER)
        .then_some(env!("UNIDESK_RELAY_SERVER"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn server_key_requires_canonical_base64_and_32_bytes() {
        let key = crate::encode64([42u8; 32]);
        assert!(validate_server_key(&key).is_ok());
        assert!(validate_server_key(key.trim_end_matches('=')).is_err());
        assert!(validate_server_key(&crate::encode64([42u8; 31])).is_err());
    }

    #[test]
    fn distribution_relay_only_applies_to_its_id_server() {
        assert_eq!(
            default_relay_for(ID_SERVER),
            Some(env!("UNIDESK_RELAY_SERVER"))
        );
        assert_eq!(default_relay_for("other.example:21116"), None);
    }
}
