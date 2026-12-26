module luau_test;

import luau;

extern usz[70] layout @cname("luauc3_layout");
extern CInt[60] constants @cname("luauc3_constants");

macro void checkLayout($Type, sz* position) {
    test::eq((sz)layout[*position], $Type::size);
    (*position)++;
    $foreach $member : $Type::members:
        test::eq((sz)layout[*position], (sz)$member.offset);
        (*position)++;
    $endforeach
}

fn void structs_match_cpp() @test {
    sz position;
    checkLayout(raw::Debug, &position);
    checkLayout(raw::Callbacks, &position);
    checkLayout(raw::CompileOptions, &position);
    checkLayout(rawlib::Reg, &position);
    checkLayout(rawlib::Strbuf, &position);
    checkLayout(rawrequire::Configuration, &position);
    test::eq(position, layout.len);
}

fn void constants_match_cpp() @test {
    CInt[*] expected = {
        raw::REGISTRYINDEX, raw::ENVIRONINDEX, raw::GLOBALSINDEX, raw::MULTRET, raw::NOREF, raw::REFNIL, raw::MINSTACK, raw::UTAG_LIMIT,
        raw::LUTAG_LIMIT, raw::MEMORY_CATEGORIES, raw::VECTOR_SIZE, (CInt)raw::IDSIZE, (CInt)rawlib::BUFFERSIZE,
        raw::Status.OK, raw::Status.YIELD, raw::Status.ERRRUN, raw::Status.ERRSYNTAX, raw::Status.ERRMEM, raw::Status.ERRERR, raw::Status.BREAK,
        raw::CoStatus.CORUN, raw::CoStatus.COSUS, raw::CoStatus.CONOR, raw::CoStatus.COFIN, raw::CoStatus.COERR,
        raw::Type.NONE, raw::Type.NIL, raw::Type.BOOLEAN, raw::Type.LIGHTUSERDATA, raw::Type.NUMBER, raw::Type.VECTOR, raw::Type.STRING,
        raw::Type.TABLE, raw::Type.FUNCTION, raw::Type.USERDATA, raw::Type.THREAD, raw::Type.BUFFER, raw::Type.CLASS, raw::Type.OBJECT,
        raw::GCOp.GCSTOP, raw::GCOp.GCRESTART, raw::GCOp.GCCOLLECT, raw::GCOp.GCCOUNT, raw::GCOp.GCCOUNTB, raw::GCOp.GCISRUNNING,
        raw::GCOp.GCSTEP, raw::GCOp.GCSETGOAL, raw::GCOp.GCSETSTEPMUL, raw::GCOp.GCSETSTEPSIZE, raw::GCOp.GCISPAUSED,
        rawrequire::NavigateResult.SUCCESS, rawrequire::NavigateResult.AMBIGUOUS, rawrequire::NavigateResult.NOT_FOUND,
        rawrequire::WriteResult.SUCCESS, rawrequire::WriteResult.BUFFER_TOO_SMALL, rawrequire::WriteResult.FAILURE,
        rawrequire::ConfigStatus.ABSENT, rawrequire::ConfigStatus.AMBIGUOUS, rawrequire::ConfigStatus.PRESENT_JSON, rawrequire::ConfigStatus.PRESENT_LUAU
    };
    test::eq(expected.len, constants.len);
    foreach (i, value : expected) test::eq(constants[i], value);
}
