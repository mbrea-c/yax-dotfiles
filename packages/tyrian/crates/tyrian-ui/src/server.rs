use std::error::Error;
use std::io::Read;
use tiny_http::{Header, Method, Request, Response, Server};
use tyrian::{
    AnchorLimits, Mode, Palette, PaletteLimits, QuantizedRgb, SAMPLE_BYTES, Trigger,
    analyze_seed_tuned, analyze_wallpaper_tuned, current_palette, follows_wallpaper,
    set_follow_wallpaper,
};

type ServerError = Box<dyn Error + Send + Sync>;

pub fn serve(page: &str, defaults: PaletteLimits) -> Result<(), Box<dyn Error>> {
    let server = Server::http("127.0.0.1:0").map_err(|error| error.to_string())?;
    let address = server.server_addr().to_string();
    let origin = format!("http://{address}");
    eprintln!("Tyrian Studio is running at {origin}/");
    for request in server.incoming_requests() {
        if let Err(error) = handle(request, &address, &origin, page, defaults) {
            eprintln!("tyrian-ui: {error}");
        }
    }
    Ok(())
}

fn handle(
    mut request: Request,
    address: &str,
    origin: &str,
    page: &str,
    defaults: PaletteLimits,
) -> Result<(), ServerError> {
    let header = |name| {
        request
            .headers()
            .iter()
            .find(|header| header.field.equiv(name))
            .map(|header| header.value.as_str())
    };
    if header("Host") != Some(address) || header("Origin").is_some_and(|value| value != origin) {
        return respond(request, 403, "text/plain", b"Forbidden".to_vec());
    }
    let (path, query) = request.url().split_once('?').unwrap_or((request.url(), ""));
    let mode = match (request.method(), path) {
        (&Method::Get, "/") => {
            return respond(
                request,
                200,
                "text/html; charset=utf-8",
                page.as_bytes().to_vec(),
            );
        }
        (&Method::Get, "/follow-wallpaper") => return selection_response(request),
        (&Method::Post, "/apply" | "/follow-wallpaper" | "/preview") => {
            if header("Origin") != Some(origin) {
                return respond(request, 403, "text/plain", b"Forbidden".to_vec());
            }
            if header("Content-Type") != Some("application/json") {
                return respond(request, 415, "text/plain", b"Expected JSON".to_vec());
            }
            let action = match path {
                "/apply" => PaletteRequest::Apply,
                "/preview" => PaletteRequest::Preview,
                _ => PaletteRequest::Follow,
            };
            return palette_request(request, action);
        }
        (&Method::Post, "/wallpaper/dark" | "/seed/dark") => Mode::Dark,
        (&Method::Post, "/wallpaper/light" | "/seed/light") => Mode::Light,
        _ => return respond(request, 404, "text/plain", b"Not found".to_vec()),
    };
    let seed = path.starts_with("/seed/");
    let expected = if seed { 3 } else { SAMPLE_BYTES };
    let Some(limits) = parse_limits(query, defaults) else {
        return respond(
            request,
            400,
            "text/plain",
            b"Expected hue 0..180, chroma 0..0.4 or 0%..100%, and lightness 0..1".to_vec(),
        );
    };
    if header("Content-Type") != Some("application/octet-stream")
        || request.body_length() != Some(expected)
    {
        return respond(
            request,
            400,
            "text/plain",
            b"Unexpected RGB sample length".to_vec(),
        );
    }

    let mut pixels = [0; SAMPLE_BYTES];
    if request
        .as_reader()
        .read_exact(&mut pixels[..expected])
        .is_err()
    {
        return respond(
            request,
            400,
            "text/plain",
            b"Incomplete RGB sample".to_vec(),
        );
    }
    let analysis = if seed {
        analyze_seed_tuned(QuantizedRgb(pixels[0], pixels[1], pixels[2]), mode, limits)
    } else {
        analyze_wallpaper_tuned(&pixels, mode, limits)
    };
    respond(
        request,
        200,
        "application/json",
        serde_json::to_vec(&analysis)?,
    )
}

fn selection_response(request: Request) -> Result<(), ServerError> {
    let selection = (|| -> std::io::Result<_> {
        Ok(
            serde_json::json!({ "followWallpaper": follows_wallpaper()?, "palette": current_palette()?.editor_view() }),
        )
    })();
    match selection {
        Ok(selection) => respond(
            request,
            200,
            "application/json",
            serde_json::to_vec(&selection)?,
        ),
        Err(e) => respond(request, 500, "text/plain", e.to_string().into_bytes()),
    }
}

#[derive(PartialEq)]
enum PaletteRequest {
    Apply,
    Preview,
    Follow,
}

fn palette_request(mut request: Request, action: PaletteRequest) -> Result<(), ServerError> {
    const LIMIT: u64 = 1024 * 1024;
    let mut body = Vec::new();
    request.as_reader().take(LIMIT + 1).read_to_end(&mut body)?;
    if body.len() as u64 > LIMIT {
        return respond(
            request,
            413,
            "text/plain",
            b"Palette exceeds 1 MiB".to_vec(),
        );
    }
    let result = match action {
        PaletteRequest::Preview => {
            return match serde_json::from_slice::<Palette>(&body) {
                Ok(palette) => respond(
                    request,
                    200,
                    "application/json",
                    serde_json::to_vec(&palette.editor_view())?,
                ),
                Err(error) => respond(request, 400, "text/plain", error.to_string().into_bytes()),
            };
        }
        PaletteRequest::Apply => serde_json::from_slice::<Palette>(&body)
            .map(|palette| Trigger::Scheme(palette).dispatch()),
        PaletteRequest::Follow => serde_json::from_slice::<bool>(&body)
            .map(|value| set_follow_wallpaper(Some(value), None)),
    };
    match result {
        Ok(Ok(())) if action == PaletteRequest::Follow => selection_response(request),
        Ok(Ok(())) => respond(request, 204, "text/plain", Vec::new()),
        Err(e) => respond(request, 400, "text/plain", e.to_string().into_bytes()),
        Ok(Err(e)) => respond(request, 500, "text/plain", e.to_string().into_bytes()),
    }
}

fn parse_limits(query: &str, defaults: PaletteLimits) -> Option<PaletteLimits> {
    if query.is_empty() {
        return Some(defaults);
    }
    let (mut ansi, mut background, mut foreground) = (None, None, None);
    // Commas and percent signs are the only escaped punctuation in these numeric triples.
    let query = query
        .replace("%2C", ",")
        .replace("%2c", ",")
        .replace("%25", "%");
    for field in query.split('&') {
        let (key, value) = field.split_once('=')?;
        let (slot, limits) = match key {
            "limits" => (&mut ansi, value.parse().ok()?),
            "background" => (&mut background, value.parse().ok()?),
            "foreground" => (&mut foreground, value.parse().ok()?),
            "influence" => {
                let mut parts = value.split(',');
                let limits = AnchorLimits::from_percent(
                    parts.next()?.parse().ok()?,
                    parts.next()?.parse().ok()?,
                    parts.next()?.parse().ok()?,
                )?;
                if parts.next().is_some() {
                    return None;
                }
                (&mut ansi, limits)
            }
            _ => return None,
        };
        if slot.replace(limits).is_some() {
            return None;
        }
    }
    Some(PaletteLimits {
        ansi: ansi.unwrap_or(defaults.ansi),
        background: background.unwrap_or(defaults.background),
        foreground: foreground.unwrap_or(defaults.foreground),
    })
}

fn respond(
    request: Request,
    status: u16,
    content_type: &str,
    body: Vec<u8>,
) -> Result<(), ServerError> {
    let response = Response::from_data(body)
        .with_status_code(status)
        .with_header(Header::from_bytes("Content-Type", content_type).expect("valid content type"))
        .with_header(Header::from_bytes("Cache-Control", "no-store").expect("valid cache policy"))
        .with_header(Header::from_bytes("X-Frame-Options", "DENY").expect("valid frame policy"));
    Ok(request.respond(response)?)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn role_queries_accept_independent_limits_and_reject_ambiguous_values() {
        let defaults = PaletteLimits {
            foreground: AnchorLimits::new(7.0, 0.034, 0.02).unwrap(),
            ..PaletteLimits::default()
        };
        assert_eq!(parse_limits("", defaults), Some(defaults));
        assert!(
            parse_limits(
                "background=180,0.04,0.02&limits=15,0.12,0.45&foreground=45,0.02,0.08",
                defaults
            )
            .is_some()
        );
        let relative = parse_limits("limits=15%2C70%25%2C0.45", defaults).unwrap();
        assert_eq!(
            serde_json::to_value(relative.ansi).unwrap()["chroma"],
            "70%"
        );
        assert_eq!(relative.foreground, defaults.foreground);
        let absolute = parse_limits("limits=15,0.12,0.45", defaults).unwrap();
        assert_eq!(serde_json::to_value(absolute.ansi).unwrap()["chroma"], 0.12);
        assert!(parse_limits("influence=100,100,100&foreground=0,0,0", defaults).is_some());
        for bad in [
            "background=200,0.04,0.02",
            "foreground=5,0.1,NaN",
            "background=0,0,0&background=180,0.1,1",
            "limits=0,0,0&influence=100,100,100",
            "limits=15,101%25,0.45",
            "limits=15,-1%25,0.45",
        ] {
            assert!(parse_limits(bad, defaults).is_none(), "{bad}");
        }
    }
}
