#pragma once

#include <expected>
#include <api_handler/api_handler.h>

class APIHandlerStrategyConfig : public APIHandler
{
public:
    APIHandlerStrategyConfig(HttpRequest* request);

private:
    std::expected<void, std::string> check_valid_instrument(Json& data);
    std::expected<void, std::string> check_valid_account(Json& data);

    virtual Task<HttpResponse> child_handle();
};
