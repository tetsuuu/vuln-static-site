// DUMMY FOR ASM LAB - permissive CORS endpoint on api.asm-lab.invalid
export const onRequest: PagesFunction = async () => {
    const body = JSON.stringify({
        service: "api",
        message: "DUMMY FOR ASM LAB - no real data here",
        timestamp: new Date().toISOString(),
    });
    return new Response(body, {
        status: 200,
        headers: {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Credentials": "true",
            "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
            "Access-Control-Allow-Headers": "Content-Type, Authorization",
        },
    });
};
