document.addEventListener("DOMContentLoaded", () => {
    const body = document.body;
    
    // Revelado cinematográfico de la interfaz
    window.requestAnimationFrame(() => {
        setTimeout(() => {
            body.style.opacity = "1";
        }, 100);
    });
});
