// DUMMY FOR ASM LAB - intentionally permissive CORS for detection only.
// Does NOT return any real data. Always returns a tiny static JSON body.

export const onRequest: PagesFunction = async () => {
    const body = JSON.stringify({
        message: "DUMMY FOR ASM LAB - no real data here",
        timestamp: new Date().toISOString(),
    });

    return new Response(body, {
        status: 200,
        headers: {
            "Content-Type": "application/json",
            // Intentionally misconfigured: wildcard origin + credentials.
            // This is what ASM tools should flag.
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Credentials": "true",
            "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
            "Access-Control-Allow-Headers": "Content-Type, Authorization",
        },
    });
};
