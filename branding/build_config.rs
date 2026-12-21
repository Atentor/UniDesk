use hbb_common::{
    base64::{engine::general_purpose::STANDARD, Engine},
    toml,
};

pub fn configure() -> toml::Value {
    println!("cargo:rerun-if-changed=branding/config.toml");
    println!("cargo:rerun-if-changed=branding/build_config.rs");
    let profile: toml::Value = include_str!("config.toml")
        .parse()
        .unwrap_or_else(|e| panic!("branding/config.toml inválido: {e}"));
    for (section, field, variable) in [
        ("application", "name", "UNIDESK_APP_NAME"),
        ("application", "company", "UNIDESK_COMPANY"),
        ("application", "website", "UNIDESK_WEBSITE"),
        ("application", "source", "UNIDESK_SOURCE"),
        ("server", "id", "UNIDESK_ID_SERVER"),
        ("server", "relay", "UNIDESK_RELAY_SERVER"),
        ("server", "api", "UNIDESK_API_SERVER"),
        ("server", "public_key", "UNIDESK_PUBLIC_KEY"),
    ] {
        let value = profile
            .get(section)
            .and_then(|s| s.get(field))
            .and_then(|v| v.as_str())
            .unwrap_or_else(|| panic!("Campo ausente ou inválido: {section}.{field}"));
        assert!(
            !value.contains(['\r', '\n']),
            "Valor multilinha em {section}.{field}"
        );
        assert!(
            field == "api" || !value.trim().is_empty(),
            "Valor vazio em {section}.{field}"
        );
        if field == "public_key" && !STANDARD.decode(value).is_ok_and(|key| key.len() == 32) {
            println!("cargo:warning=server.public_key incompatível com o cliente. Confira a chave pública original do hbbs. Sessões por ID requerem Base64 canônico de 32 bytes.");
        }
        println!("cargo:rustc-env={variable}={value}");
    }
    assert_eq!(profile["updates"]["enabled"].as_bool(), Some(false),
        "O atualizador da distribuição precisa de um provedor e metadados assinados da Atentor antes de ser habilitado.");
    profile
}
