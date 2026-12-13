local _, ns = ...

local L = {
    ERROR = "something could not be set up: %s",
    TITLE = "EasyBank",
    TAB_BANK = "Bank",
    TAB_BAGS = "Bags",
    TAB_ALL = "All",
    SEARCH = "Search an item",
    ALL_CHARACTERS = "All characters",
    BANK_SEEN = "seen %s ago",
    FREE = "%s: %s%d|r free of %d",
    BANK_NEVER = "Bank not opened yet with this character",
    BANK_NEVER_ALL = "Open the bank once with each character",
    EMPTY_BANK = "Nothing here yet: open the bank once with this character.",
    EMPTY = "Nothing here.",
    NO_MATCH = "Nothing found.",
    IN_BAGS = "bags",
    IN_BANK = "bank",
    TOOLTIP_HEADER = "EasyBank",
    MINIMAP_CLICK = "Click: open EasyBank",
    MINUTES = "%d min",
    HOURS = "%d h",
    DAYS = "%d d",
    MOMENTS = "moments",
    HELP = {
        "/eb - open or close the window",
        "/eb minimap - show or hide the minimap button",
    },
}

if GetLocale() == "ptBR" then
    L.ERROR = "algo não pôde ser montado: %s"
    L.TAB_BANK = "Banco"
    L.TAB_BAGS = "Bolsas"
    L.TAB_ALL = "Tudo"
    L.SEARCH = "Buscar item"
    L.ALL_CHARACTERS = "Todos os personagens"
    L.BANK_SEEN = "visto há %s"
    L.FREE = "%s: %s%d|r livres de %d"
    L.BANK_NEVER = "Banco ainda não aberto com este personagem"
    L.BANK_NEVER_ALL = "Abra o banco uma vez com cada personagem"
    L.EMPTY_BANK = "Nada aqui ainda: abra o banco uma vez com este personagem."
    L.EMPTY = "Nada aqui."
    L.NO_MATCH = "Nada encontrado."
    L.IN_BAGS = "bolsas"
    L.IN_BANK = "banco"
    L.MINIMAP_CLICK = "Clique: abrir o EasyBank"
    L.MOMENTS = "instantes"
    L.HELP = {
        "/eb - abre ou fecha a janela",
        "/eb minimap - mostra ou esconde o botão do minimapa",
    }
end

ns.L = L
